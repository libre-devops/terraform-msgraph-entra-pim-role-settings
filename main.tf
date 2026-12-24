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

# The PIM policy of each group, for its members or its owners. Graph answers 404 for the first few
# seconds of a new group's life, so this waits for a group made in the same apply.
data "msgraph_resource" "group_policy_assignment" {
  for_each = var.groups

  url         = "policies/roleManagementPolicyAssignments"
  api_version = var.api_version

  query_parameters = {
    "$filter" = ["scopeId eq '${lower(each.value.group_id)}' and scopeType eq 'Group' and roleDefinitionId eq '${each.value.role}'"]
  }

  response_export_values = {
    policy_id = "value[0].policyId"
  }

  retry = { error_message_regex = concat(["ResourceNotFound"], var.retry_error_message_regex == null ? [] : var.retry_error_message_regex) }

  timeouts {
    read = var.timeouts.read == null ? "2m" : var.timeouts.read
  }

  lifecycle {
    postcondition {
      condition     = try(self.output.policy_id, null) != null
      error_message = "Found no PIM policy for the ${each.value.role}s of the group \"${each.key}\". Check the group exists, that its membership is not dynamic or synced from on-premises, and that the identity can read PIM for Groups policies (RoleManagementPolicy.Read.AzureADGroup)."
    }
  }
}

# One PATCH per role, carrying every rule behind the settings given. Rules sent one by one at the same
# moment overwrite each other, though Graph accepts each, so a role's rules go together. They are read
# back filtered to the same rules in the same order, so a rule the module does not write is never in a
# plan. A rule cannot be created or deleted, only changed, so destroying this leaves the rules as they
# were last written; the README says so.
resource "msgraph_update_resource" "this" {
  for_each = { for k, r in var.roles : k => local.rule_ids[k] if length(local.rule_ids[k]) > 0 }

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

# What each entry in groups is about. Another group, or another role, has another policy, so a change
# here replaces the settings below.
resource "terraform_data" "group" {
  for_each = var.groups

  input = "${lower(each.value.group_id)} ${each.value.role}"
}

# The same PATCH for each group, but its address stays as first written. A new group shows a
# placeholder policy, and the first write gives it one of its own under another id. Graph keeps
# answering at the first address; following the new one would change every second plan, and the
# provider fails when an address changes.
#
# Graph may not find a new group at once, so the write is tried again. The pattern names the PATCH:
# trying a read again would leave every plan waiting on a group that is gone.
resource "msgraph_update_resource" "group" {
  for_each = { for k, g in var.groups : k => local.rule_ids["group:${k}"] if length(local.rule_ids["group:${k}"]) > 0 }

  url                     = "policies/roleManagementPolicies/${data.msgraph_resource.group_policy_assignment[each.key].output.policy_id}"
  api_version             = var.api_version
  body                    = { rules = [for id in each.value : local.rules["group:${each.key}|${id}"].body] }
  update_method           = "PATCH"
  ignore_missing_property = true

  read_query_parameters = {
    "$expand" = ["rules($filter=${join(" or ", [for id in each.value : "id eq '${id}'"])};$orderby=id)"]
  }

  response_export_values = {
    id = "id"
  }

  retry = { error_message_regex = concat(["(?s)^PATCH .*RESPONSE 404"], var.retry_error_message_regex == null ? [] : var.retry_error_message_regex) }

  timeouts {
    create = var.timeouts.create == null ? "5m" : var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update == null ? "5m" : var.timeouts.update
  }

  lifecycle {
    ignore_changes       = [url]
    replace_triggered_by = [terraform_data.group[each.key]]
  }
}
