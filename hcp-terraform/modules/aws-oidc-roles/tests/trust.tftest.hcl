# Real AWS provider with fake keys, so the policy JSON is the real thing. Every resource is overridden, so nothing calls AWS.
provider "aws" {
  region                      = "us-west-2"
  access_key                  = "fake"
  secret_key                  = "fake"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

override_resource {
  target = aws_iam_openid_connect_provider.hcp_terraform
  values = { arn = "arn:aws:iam::111122223333:oidc-provider/app.terraform.io" }
}

override_resource {
  target = aws_iam_role.this
}

override_resource {
  target = aws_iam_role_policy.this
}

variables {
  hostname     = "app.terraform.io"
  organization = "acme"
  project_name = "delivery-platform"
  region       = "us-west-2"
  workspaces = {
    network-dev  = { env = "dev", layer = "network" }
    service-prod = { env = "prod", layer = "service" }
  }
}

run "trust_is_exact" {
  assert {
    condition     = length(aws_iam_role.this) == 4
    error_message = "Two workspaces should give four roles: a plan and an apply role each."
  }

  assert {
    condition = (
      jsondecode(aws_iam_role.this["service-prod-apply"].assume_role_policy).Statement[0].Condition.StringEquals["app.terraform.io:sub"]
      == "organization:acme:project:delivery-platform:workspace:service-prod:run_phase:apply"
    )
    error_message = "The prod apply role must trust one workspace and one phase, nothing else."
  }

  assert {
    condition = alltrue([
      for r in aws_iam_role.this :
      keys(jsondecode(r.assume_role_policy).Statement[0].Condition) == ["StringEquals"]
      && jsondecode(r.assume_role_policy).Statement[0].Condition.StringEquals["app.terraform.io:aud"] == "aws.workload.identity"
    ])
    error_message = "Trust must check the audience and must not use StringLike."
  }
}

run "plan_role_cannot_write" {
  assert {
    condition = alltrue(flatten([
      for k, p in aws_iam_role_policy.this : [
        for s in jsondecode(p.policy).Statement : [
          for a in flatten([s.Action]) : can(regex("^(ec2:Describe|s3:Get|s3:List)", a))
        ]
      ] if endswith(k, "-plan")
    ]))
    error_message = "A plan role holds a write action. A pull request could use it."
  }

  assert {
    condition     = !strcontains(aws_iam_role_policy.this["network-dev-apply"].policy, "s3:")
    error_message = "The network layer has no business in S3."
  }

  assert {
    condition = alltrue(flatten([
      for p in aws_iam_role_policy.this : [
        for s in jsondecode(p.policy).Statement : s.Condition.StringEquals["aws:RequestedRegion"] == "us-west-2"
      ]
    ]))
    error_message = "Every statement must be pinned to one region."
  }
}

run "wildcard_workspace_is_refused" {
  command = plan
  variables {
    workspaces = { "network-*" = { env = "dev", layer = "network" } }
  }
  expect_failures = [var.workspaces]
}
