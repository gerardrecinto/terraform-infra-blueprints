terraform {
  required_version = ">= 1.11"

  # Organization and workspace come from TF_CLOUD_ORGANIZATION and TF_WORKSPACE,
  # so the same code serves dev, staging and prod.
  cloud {}

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      environment = var.environment
      owner       = "platform"
      cost_center = "shared-infra"
    }
  }
}

variable "region" {
  description = "AWS region. Set by the shared variable set."
  type        = string
}

variable "environment" {
  description = "dev, staging or prod. Set on the workspace."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging or prod."
  }
}

variable "vpc_cidr" {
  description = "VPC range. Set on the workspace."
  type        = string
}

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "delivery-${var.environment}" }
}

# Private only. No NAT gateway, because this example needs no outbound access and a NAT bills by the hour.
resource "aws_subnet" "private" {
  for_each = { a = 0, b = 1 }

  vpc_id            = aws_vpc.this.id
  availability_zone = "${var.region}${each.key}"
  cidr_block        = cidrsubnet(var.vpc_cidr, 4, each.value)

  tags = { Name = "delivery-${var.environment}-private-${each.key}" }
}

output "vpc_id" {
  description = "Read by the service workspace in the same environment."
  value       = aws_vpc.this.id
}

output "private_subnet_ids" {
  description = "Private subnets by zone suffix."
  value       = { for k, s in aws_subnet.private : k => s.id }
}
