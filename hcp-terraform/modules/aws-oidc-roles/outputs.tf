output "plan_role_arns" {
  description = "Workspace name to plan role ARN."
  value       = { for name in keys(var.workspaces) : name => aws_iam_role.this["${name}-plan"].arn }
}

output "apply_role_arns" {
  description = "Workspace name to apply role ARN."
  value       = { for name in keys(var.workspaces) : name => aws_iam_role.this["${name}-apply"].arn }
}
