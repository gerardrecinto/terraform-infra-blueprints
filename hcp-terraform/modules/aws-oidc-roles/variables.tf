variable "hostname" {
  description = "HCP Terraform or Terraform Enterprise hostname, no scheme."
  type        = string
}

variable "organization" {
  description = "Organization in the token subject."
  type        = string
}

variable "project_name" {
  description = "Project in the token subject."
  type        = string
}

variable "region" {
  description = "Region the roles may act in."
  type        = string
}

variable "audience" {
  description = "Audience HCP Terraform puts in the token."
  type        = string
  default     = "aws.workload.identity"
}

variable "workspaces" {
  description = "Workspace name to environment and layer. Layer picks the permission set."
  type = map(object({
    env   = string
    layer = string
  }))

  validation {
    condition     = alltrue([for w in values(var.workspaces) : contains(["network", "service"], w.layer)])
    error_message = "layer must be network or service."
  }

  # The whole subject is matched exactly. A wildcard would let another workspace in.
  validation {
    condition     = alltrue([for name in keys(var.workspaces) : !strcontains(name, "*")])
    error_message = "Workspace names cannot contain a wildcard."
  }
}
