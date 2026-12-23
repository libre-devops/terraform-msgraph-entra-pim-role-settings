# A role given by display name is looked up, so a typo fails the plan here, naming the role, rather
# than at the first rule.
data "msgraph_resource" "role_definition" {
  for_each = local.named_roles

  url         = "roleManagement/directory/roleDefinitions"
  api_version = var.api_version

  query_parameters = {
    "$filter" = ["displayName eq '${replace(each.key, "'", "''")}'"]
    "$select" = ["id,displayName"]
  }

  response_export_values = {
    id = "value[0].id"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    read = var.timeouts.read
  }

  lifecycle {
    postcondition {
      condition     = try(self.output.id, null) != null
      error_message = "No Microsoft Entra directory role is named \"${each.key}\". Use the role's display name exactly as Entra shows it, or its role definition id."
    }
  }
}

# The PIM policy Entra assigned to each role, at the directory scope. Every role has one; the
# module edits its rules and never creates or deletes a policy.
data "msgraph_resource" "policy_assignment" {
  for_each = var.roles

  url         = "policies/roleManagementPolicyAssignments"
  api_version = var.api_version

  query_parameters = {
    "$filter" = ["scopeId eq '/' and scopeType eq 'DirectoryRole' and roleDefinitionId eq '${local.role_definition_ids[each.key]}'"]
  }

  response_export_values = {
    policy_id = "value[0].policyId"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    read = var.timeouts.read
  }

  lifecycle {
    postcondition {
      condition     = try(self.output.policy_id, null) != null
      error_message = "Found no PIM policy for the role \"${each.key}\" at the directory scope. Check the role exists, and that the identity can read role management policies (RoleManagementPolicy.Read.Directory)."
    }
  }
}

# One PATCH per role, carrying every rule behind the settings given. Rules sent one by one at the same
# moment overwrite each other, though Graph accepts each, so a role's rules go together. They are read
# back filtered to the same rules in the same order, so a rule the module does not write is never in a
# plan. A rule cannot be created or deleted, only changed, so destroying this leaves the rules as they
# were last written; the README says so.
resource "msgraph_update_resource" "this" {
  for_each = { for k, ids in local.rule_ids : k => ids if length(ids) > 0 }

  url                     = "policies/roleManagementPolicies/${local.policy_ids[each.key]}"
  api_version             = var.api_version
  body                    = { rules = [for id in each.value : local.rules["${each.key}|${id}"].body] }
  update_method           = "PATCH"
  ignore_missing_property = true

  read_query_parameters = {
    "$expand" = ["rules($filter=${join(" or ", [for id in each.value : "id eq '${id}'"])};$orderby=id)"]
  }

  response_export_values = {
    id = "id"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }
}
