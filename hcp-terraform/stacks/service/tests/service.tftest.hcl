mock_provider "aws" {}

variables {
  region           = "us-west-2"
  environment      = "prod"
  tfc_organization = "acme"
}

run "vpc_comes_from_network_state" {
  override_data {
    target = data.terraform_remote_state.network[0]
    values = { outputs = { vpc_id = "vpc-from-state" } }
  }

  assert {
    condition     = aws_security_group.service.vpc_id == "vpc-from-state"
    error_message = "Service must use the VPC the network workspace published."
  }

  assert {
    condition     = aws_s3_bucket.artifacts.force_destroy == false
    error_message = "A bucket with objects in it must not be deletable by accident."
  }
}

run "laptop_plan_skips_remote_state" {
  variables { vpc_id = "vpc-local" }

  assert {
    condition     = length(data.terraform_remote_state.network) == 0
    error_message = "Setting vpc_id must avoid any call to HCP Terraform."
  }
}
