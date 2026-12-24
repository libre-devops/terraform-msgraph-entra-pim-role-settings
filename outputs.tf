output "group_rules" {
  description = "Map of group label to the ids of the PIM rules this module writes for it. A rule not listed is left as it is in the tenant."
  value       = { for k, g in var.groups : k => local.rule_ids["group:${k}"] }
}

output "policy_ids" {
  description = "Map of role (as given) to the id of the PIM policy whose rules the module edits."
  value       = local.policy_ids
}

output "role_definition_ids" {
  description = "Map of role (as given) to its role definition id: looked up for a display name, as given for an id."
  value       = local.role_definition_ids
}

output "rules" {
  description = "Map of role (as given) to the ids of the PIM rules this module writes for it. A rule not listed is left as it is in the tenant."
  value       = { for k, r in var.roles : k => local.rule_ids[k] }
}
