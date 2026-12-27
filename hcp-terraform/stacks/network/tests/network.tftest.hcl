mock_provider "aws" {}

variables {
  region      = "us-west-2"
  environment = "staging"
  vpc_cidr    = "10.20.0.0/16"
}

run "two_private_subnets" {
  assert {
    condition     = [for s in aws_subnet.private : s.cidr_block] == ["10.20.0.0/20", "10.20.16.0/20"]
    error_message = "Subnets must be the first two /20 blocks."
  }

  assert {
    condition     = alltrue([for s in aws_subnet.private : s.map_public_ip_on_launch != true])
    error_message = "Subnets must stay private."
  }
}

run "unknown_environment_is_refused" {
  command = plan
  variables { environment = "production" }
  expect_failures = [var.environment]
}
