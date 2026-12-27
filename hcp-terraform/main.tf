locals {
  hostname = "app.terraform.io"

  # Each layer gets one workspace per environment. A new layer also needs a permission set in aws-oidc-roles.
  layers = ["network", "service"]

  workspaces = merge([
    for env, cfg in var.environments : {
      for layer in local.layers : "${layer}-${env}" => {
        env        = env
        layer      = layer
        auto_apply = cfg.auto_apply
      }
    }
  ]...)
}

resource "tfe_project" "this" {
  name        = var.project_name
  description = "Network and service stacks for every environment. Managed by hcp-terraform/."
}

resource "tfe_workspace" "this" {
  for_each = local.workspaces

  name              = each.key
  project_id        = tfe_project.this.id
  working_directory = "hcp-terraform/stacks/${each.value.layer}"
  terraform_version = "~> 1.17.0"

  # Pull requests get a plan-only run. Merges get a real run.
  speculative_enabled = true
  auto_apply          = each.value.auto_apply

  # A run started by another workspace always waits for a person.
  auto_apply_run_trigger = false

  # Queue nothing until the variables and roles exist.
  queue_all_runs     = false
  allow_destroy_plan = each.value.env != "prod"

  # Only files this workspace reads start a run.
  file_triggers_enabled = true
  trigger_patterns      = ["hcp-terraform/stacks/${each.value.layer}/**/*"]

  dynamic "vcs_repo" {
    for_each = var.vcs == null ? [] : [var.vcs]
    content {
      identifier                 = vcs_repo.value.repository
      branch                     = vcs_repo.value.branch
      github_app_installation_id = vcs_repo.value.github_app_installation_id
    }
  }

  tags = {
    environment = each.value.env
    layer       = each.value.layer
  }
}

resource "tfe_workspace_settings" "this" {
  for_each = local.workspaces

  workspace_id        = tfe_workspace.this[each.key].id
  execution_mode      = "remote"
  assessments_enabled = var.drift_detection

  # State stays private to the workspace, except network state, which service in the same environment reads.
  global_remote_state       = false
  remote_state_consumer_ids = each.value.layer == "network" ? [tfe_workspace.this["service-${each.value.env}"].id] : []
}

# A successful network apply queues a service run in the same environment.
resource "tfe_run_trigger" "service_after_network" {
  for_each = var.environments

  workspace_id  = tfe_workspace.this["service-${each.key}"].id
  sourceable_id = tfe_workspace.this["network-${each.key}"].id
}

module "aws_roles" {
  source = "./modules/aws-oidc-roles"

  hostname     = local.hostname
  organization = var.organization
  project_name = tfe_project.this.name
  region       = var.region
  workspaces   = { for name, w in local.workspaces : name => { env = w.env, layer = w.layer } }
}

# Same value everywhere: one set, attached to the project.
resource "tfe_variable_set" "shared" {
  name              = "${var.project_name}-shared"
  description       = "Settings every workspace in the project uses."
  parent_project_id = tfe_project.this.id
}

resource "tfe_project_variable_set" "shared" {
  project_id      = tfe_project.this.id
  variable_set_id = tfe_variable_set.shared.id
}

resource "tfe_variable" "shared" {
  for_each = {
    TFC_AWS_PROVIDER_AUTH = { value = "true", category = "env" }
    region                = { value = var.region, category = "terraform" }
  }

  key             = each.key
  value           = each.value.value
  category        = each.value.category
  variable_set_id = tfe_variable_set.shared.id
}

resource "tfe_variable" "datadog_api_key" {
  count = var.datadog_api_key_version == null ? 0 : 1

  key              = "DD_API_KEY"
  value_wo         = var.datadog_api_key
  value_wo_version = var.datadog_api_key_version
  category         = "env"
  sensitive        = true
  variable_set_id  = tfe_variable_set.shared.id
}

# Different per workspace: its own two roles. No AWS keys are stored anywhere.
resource "tfe_variable" "plan_role" {
  for_each = local.workspaces

  key          = "TFC_AWS_PLAN_ROLE_ARN"
  value        = module.aws_roles.plan_role_arns[each.key]
  category     = "env"
  workspace_id = tfe_workspace.this[each.key].id
}

resource "tfe_variable" "apply_role" {
  for_each = local.workspaces

  key          = "TFC_AWS_APPLY_ROLE_ARN"
  value        = module.aws_roles.apply_role_arns[each.key]
  category     = "env"
  workspace_id = tfe_workspace.this[each.key].id
}

resource "tfe_variable" "environment" {
  for_each = local.workspaces

  key          = "environment"
  value        = each.value.env
  category     = "terraform"
  workspace_id = tfe_workspace.this[each.key].id
}

resource "tfe_variable" "vpc_cidr" {
  for_each = var.environments

  key          = "vpc_cidr"
  value        = each.value.vpc_cidr
  category     = "terraform"
  workspace_id = tfe_workspace.this["network-${each.key}"].id
}

resource "tfe_variable" "organization" {
  for_each = var.environments

  key          = "tfc_organization"
  value        = var.organization
  category     = "terraform"
  workspace_id = tfe_workspace.this["service-${each.key}"].id
}

data "tfe_slug" "policies" {
  source_path = "${path.module}/policies"
}

resource "tfe_policy_set" "guardrails" {
  name          = "${var.project_name}-guardrails"
  description   = "Tags, public access, cost and prod delete rules. Tested in CI with opa test."
  kind          = "opa"
  agent_enabled = true
  overridable   = false
  slug          = data.tfe_slug.policies
  workspace_ids = [for w in tfe_workspace.this : w.id]
}
