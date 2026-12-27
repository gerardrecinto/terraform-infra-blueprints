# Mocked providers: this checks what would be created. It does not talk to HCP Terraform or AWS.
mock_provider "tfe" {
  mock_resource "tfe_project" {
    defaults = { id = "prj-Mock111111111111" }
  }
  mock_resource "tfe_variable_set" {
    defaults = { id = "varset-Mock111111111111" }
  }
}

# The provider checks the ID format, and the wiring test needs each ID to be different.
override_resource {
  target = tfe_workspace.this["network-dev"]
  values = { id = "ws-Mock111111111111" }
}

override_resource {
  target = tfe_workspace.this["service-dev"]
  values = { id = "ws-Mock222222222222" }
}

override_resource {
  target = tfe_workspace.this["network-staging"]
  values = { id = "ws-Mock333333333333" }
}

override_resource {
  target = tfe_workspace.this["service-staging"]
  values = { id = "ws-Mock444444444444" }
}

override_resource {
  target = tfe_workspace.this["network-prod"]
  values = { id = "ws-Mock555555555555" }
}

override_resource {
  target = tfe_workspace.this["service-prod"]
  values = { id = "ws-Mock666666666666" }
}

mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mock" }
  }
}

variables {
  organization = "acme"
}

run "one_workspace_per_layer_and_environment" {
  assert {
    condition = (
      toset(keys(tfe_workspace.this))
      == toset(["network-dev", "network-staging", "network-prod", "service-dev", "service-staging", "service-prod"])
    )
    error_message = "Expected network and service workspaces for dev, staging and prod."
  }

  assert {
    condition     = alltrue([for k, w in tfe_workspace.this : w.auto_apply == endswith(k, "-dev")])
    error_message = "Only dev applies without a person."
  }

  assert {
    condition     = alltrue([for w in tfe_workspace.this : w.speculative_enabled && !w.auto_apply_run_trigger])
    error_message = "Pull requests need speculative plans, and triggered runs must wait."
  }

  assert {
    condition     = alltrue([for k, w in tfe_workspace.this : w.allow_destroy_plan == !endswith(k, "-prod")])
    error_message = "Prod workspaces must refuse destroy plans."
  }

  assert {
    condition     = alltrue([for s in tfe_workspace_settings.this : s.assessments_enabled && !s.global_remote_state])
    error_message = "Drift detection must be on and state must stay private."
  }
}

run "network_feeds_service_in_the_same_environment" {
  assert {
    condition = alltrue([
      for env in ["dev", "staging", "prod"] :
      tfe_run_trigger.service_after_network[env].sourceable_id == tfe_workspace.this["network-${env}"].id
      && tfe_run_trigger.service_after_network[env].workspace_id == tfe_workspace.this["service-${env}"].id
      && tfe_workspace_settings.this["network-${env}"].remote_state_consumer_ids == toset([tfe_workspace.this["service-${env}"].id])
    ])
    error_message = "A network apply must queue service in its own environment and share state with nothing else."
  }
}

run "no_static_aws_keys" {
  assert {
    condition = alltrue([
      for v in concat(values(tfe_variable.shared), values(tfe_variable.plan_role), values(tfe_variable.apply_role)) :
      !contains(["AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY"], v.key)
    ])
    error_message = "Runs use short-lived OIDC credentials. No key belongs in a variable."
  }

  assert {
    condition     = length(tfe_variable.datadog_api_key) == 0
    error_message = "No Datadog key is managed until a version is set."
  }
}

run "prod_auto_apply_is_refused" {
  command = plan
  variables {
    environments = { prod = { vpc_cidr = "10.30.0.0/16", auto_apply = true } }
  }
  expect_failures = [var.environments]
}

run "vcs_link_is_optional" {
  command = plan
  variables {
    vcs = { repository = "acme/infra", github_app_installation_id = "ghain-mock" }
  }
  assert {
    condition     = alltrue([for w in tfe_workspace.this : w.vcs_repo[0].branch == "main"])
    error_message = "Every environment follows main. Promotion is a confirm, not a branch."
  }
}
