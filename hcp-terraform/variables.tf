variable "organization" {
  description = "HCP Terraform organization that owns the project."
  type        = string
}

variable "project_name" {
  description = "HCP Terraform project. It is part of the OIDC subject, so renaming it breaks AWS trust until this is applied."
  type        = string
  default     = "delivery-platform"
}

variable "region" {
  description = "AWS region for every environment."
  type        = string
  default     = "us-west-2"
}

variable "vcs" {
  description = "GitHub App connection. Null creates workspaces with no VCS link, so runs start from the CLI or API."
  type = object({
    repository                 = string
    branch                     = optional(string, "main")
    github_app_installation_id = string
  })
  default = null
}

variable "environments" {
  description = "One entry per environment, lowest risk first."
  type = map(object({
    vpc_cidr   = string
    auto_apply = bool
  }))
  default = {
    dev     = { vpc_cidr = "10.10.0.0/16", auto_apply = true }
    staging = { vpc_cidr = "10.20.0.0/16", auto_apply = false }
    prod    = { vpc_cidr = "10.30.0.0/16", auto_apply = false }
  }

  validation {
    condition     = !try(var.environments["prod"].auto_apply, false)
    error_message = "prod cannot auto-apply. A person confirms every production apply."
  }

  validation {
    condition     = alltrue([for e in values(var.environments) : can(cidrnetmask(e.vpc_cidr))])
    error_message = "Every vpc_cidr must be a valid IPv4 CIDR block."
  }
}

variable "drift_detection" {
  description = "Turn on health assessments. Check that your HCP Terraform plan includes them."
  type        = bool
  default     = true
}

variable "datadog_api_key" {
  description = "Optional. Sent write-only: it never lands in this state file."
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true
}

variable "datadog_api_key_version" {
  description = "Raise this by one to rotate the key. Null means no key is managed here."
  type        = number
  default     = null
}
