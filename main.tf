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

# One PATCH per rule behind the settings given. A rule cannot be created or deleted, only changed,
# so destroying this resource leaves the rule as it was last written; the README says so.
resource "msgraph_update_resource" "this" {
  for_each = local.rules

  url                     = "policies/roleManagementPolicies/${local.policy_ids[each.value.role]}/rules/${each.value.rule}"
  api_version             = var.api_version
  body                    = each.value.body
  update_method           = "PATCH"
  ignore_missing_property = true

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
