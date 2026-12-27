terraform {
  # 1.11 for write-only arguments, which keep the Datadog key out of state.
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    tfe = {
      source  = "hashicorp/tfe"
      version = "~> 0.84"
    }
  }
}

provider "tfe" {
  organization = var.organization
}

provider "aws" {
  region = var.region
}
