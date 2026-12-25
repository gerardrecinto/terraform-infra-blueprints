mock_provider "aws" {}

variables {
  service_name = "ssh-gateway"
  environment  = "dev"
  vpc_id       = "vpc-provider"
  subnet_ids   = ["subnet-aaa"]
  nlb_arn      = "arn:aws:elasticloadbalancing:us-east-1:123456789012:loadbalancer/net/gw/1234567890abcdef"
}

run "endpoint_opens_only_the_service_ports_and_no_outbound" {
  command = plan

  assert {
    condition     = length(aws_security_group.endpoint.egress) == 0
    error_message = "The endpoint only answers, so its security group must allow no outbound traffic."
  }

  assert {
    condition     = toset([for r in aws_security_group.endpoint.ingress : r.from_port]) == toset([22, 443])
    error_message = "Inbound must be the service ports only."
  }
}
