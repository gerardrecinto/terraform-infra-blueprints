output "workspace_ids" {
  description = "Workspace name to ID."
  value       = { for name, w in tfe_workspace.this : name => w.id }
}

output "plan_role_arns" {
  description = "Read-only role each workspace assumes while planning."
  value       = module.aws_roles.plan_role_arns
}

output "apply_role_arns" {
  description = "Write role each workspace assumes while applying."
  value       = module.aws_roles.apply_role_arns
}
