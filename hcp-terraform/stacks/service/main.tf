terraform {
  required_version = ">= 1.11"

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
}

variable "tfc_organization" {
  description = "Organization that holds the network workspace. Also the bucket name prefix."
  type        = string
}

variable "vpc_id" {
  description = "Set this to plan on a laptop. Left null in HCP Terraform, where it comes from the network workspace."
  type        = string
  default     = null
}

# Works with the run's own token because the network workspace lists this one as a state consumer.
data "terraform_remote_state" "network" {
  count   = var.vpc_id == null ? 1 : 0
  backend = "remote"

  config = {
    organization = var.tfc_organization
    workspaces   = { name = "network-${var.environment}" }
  }
}

locals {
  vpc_id = var.vpc_id != null ? var.vpc_id : data.terraform_remote_state.network[0].outputs.vpc_id
}

resource "aws_security_group" "service" {
  name        = "service-${var.environment}"
  description = "HTTPS from inside the VPC range"
  vpc_id      = local.vpc_id

  ingress {
    description = "HTTPS from private ranges"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/8"]
  }
}

resource "aws_s3_bucket" "artifacts" {
  bucket = "${var.tfc_organization}-artifacts-${var.environment}"

  # Second lock on prod data. The policy set is the first.
  force_destroy = false
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket                  = aws_s3_bucket.artifacts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  versioning_configuration {
    status = "Enabled"
  }
}
