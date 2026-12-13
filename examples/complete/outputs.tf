output "policy_ids" {
  description = "Role to the PIM policy the module edits."
  value       = module.pim_role_settings.policy_ids
}

output "role_definition_ids" {
  description = "Role to its role definition id."
  value       = module.pim_role_settings.role_definition_ids
}

output "rules" {
  description = "Role to the PIM rules the module writes."
  value       = module.pim_role_settings.rules
}
