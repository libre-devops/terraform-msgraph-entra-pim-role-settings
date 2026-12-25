# -------------------------------------------------------------------------------------------------
# From the friendly settings in var.roles and var.groups to the PIM rules Graph holds. Each policy has
# 17 fixed rules, named <kind>_<caller>_<level> (Notification rules add the recipient after the kind).
# Only the rules behind the settings the caller gave are written, each whole, with its derived type
# and its target; the rest are left as they are.
# -------------------------------------------------------------------------------------------------

locals {
  guid_pattern = "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"

  # The built-in role's template id, the same in every tenant.
  global_administrator_id = "62e90394-69f5-4237-9190-012177145e10"

  # Roles given by display name are looked up; a role given by its id is used as it is.
  named_roles = { for k, r in var.roles : k => r if !can(regex(local.guid_pattern, k)) }

  role_definition_ids = {
    for k, r in var.roles : k => can(regex(local.guid_pattern, k)) ? lower(k) : try(tostring(data.msgraph_resource.role_definition[k].output.id), null)
  }

  policy_ids = {
    for k, r in var.roles : k => try(tostring(data.msgraph_resource.policy_assignment[k].output.policy_id), null)
  }

  # A role and a group take the same settings and have the same rules, so the rules are built from one
  # map. The prefix keeps a group's label apart from a role of the same name.
  settings = merge(var.roles, { for k, g in var.groups : "group:${k}" => g })

  # Every rule names who it applies to (the caller), and to what (the level).
  targets = {
    for t in ["Admin_Assignment", "Admin_Eligibility", "EndUser_Assignment"] : t => {
      "@odata.type"       = "microsoft.graph.unifiedRoleManagementPolicyRuleTarget"
      caller              = split("_", t)[0]
      operations          = ["all"]
      level               = split("_", t)[1]
      inheritableSettings = []
      enforcedSettings    = []
    }
  }

  notification_events     = { eligible_assigned = "Admin_Eligibility", active_assigned = "Admin_Assignment", activated = "EndUser_Assignment" }
  notification_recipients = { admin = "Admin", assignee = "Requestor", approver = "Approver" }
}

locals {
  # Activation: how long it lasts.
  activation_expiration_rules = {
    for k, r in local.settings : "${k}|Expiration_EndUser_Assignment" => {
      subject = k
      rule    = "Expiration_EndUser_Assignment"
      body = {
        "@odata.type"        = "#microsoft.graph.unifiedRoleManagementPolicyExpirationRule"
        id                   = "Expiration_EndUser_Assignment"
        isExpirationRequired = true
        maximumDuration      = r.activation.maximum_duration
        target               = local.targets["EndUser_Assignment"]
      }
    } if try(r.activation.maximum_duration, null) != null
  }

  # Activation: what it needs, in the order Graph returns it (MFA, justification, ticket), since the
  # plan compares lists in order. MFA, justification and a ticket are one rule and the authentication
  # context another, but the admin center treats MFA and a context as one choice, so both rules are
  # written together: switching from one to the other then turns the old one off.
  activation_requirements_given = {
    for k, r in local.settings : k => anytrue([
      for v in [try(r.activation.require_mfa, null), try(r.activation.authentication_context, null), try(r.activation.require_justification, null), try(r.activation.require_ticket, null)] : v != null
    ])
  }

  activation_enablement_rules = {
    for k, r in local.settings : "${k}|Enablement_EndUser_Assignment" => {
      subject = k
      rule    = "Enablement_EndUser_Assignment"
      body = {
        "@odata.type" = "#microsoft.graph.unifiedRoleManagementPolicyEnablementRule"
        id            = "Enablement_EndUser_Assignment"
        enabledRules = compact([
          try(r.activation.require_mfa, false) == true ? "MultiFactorAuthentication" : "",
          try(r.activation.require_justification, false) == true ? "Justification" : "",
          try(r.activation.require_ticket, false) == true ? "Ticketing" : "",
        ])
        target = local.targets["EndUser_Assignment"]
      }
    } if local.activation_requirements_given[k]
  }

  activation_context_rules = {
    for k, r in local.settings : "${k}|AuthenticationContext_EndUser_Assignment" => {
      subject = k
      rule    = "AuthenticationContext_EndUser_Assignment"
      body = {
        for bk, bv in {
          "@odata.type" = "#microsoft.graph.unifiedRoleManagementPolicyAuthenticationContextRule"
          id            = "AuthenticationContext_EndUser_Assignment"
          isEnabled     = try(r.activation.authentication_context, null) != null
          claimValue    = try(r.activation.authentication_context, null)
          target        = local.targets["EndUser_Assignment"]
        } : bk => bv if bv != null
      }
    } if local.activation_requirements_given[k]
  }

  # Activation: who approves it. One stage, as the admin center offers.
  # The condition has no try(), which would make the whole approval unknown, and the plan fail, when an
  # approver group is made in the same apply.
  activation_approval_rules = {
    for k, r in local.settings : "${k}|Approval_EndUser_Assignment" => {
      subject = k
      rule    = "Approval_EndUser_Assignment"
      body = {
        "@odata.type" = "#microsoft.graph.unifiedRoleManagementPolicyApprovalRule"
        id            = "Approval_EndUser_Assignment"
        target        = local.targets["EndUser_Assignment"]
        setting = {
          "@odata.type"                    = "microsoft.graph.approvalSettings"
          isApprovalRequired               = r.activation.approval.required
          isApprovalRequiredForExtension   = false
          isRequestorJustificationRequired = true
          approvalMode                     = "SingleStage"
          approvalStages = [
            {
              approvalStageTimeOutInDays      = 1
              isApproverJustificationRequired = r.activation.approval.require_approver_justification
              escalationTimeInMinutes         = 0
              isEscalationEnabled             = false
              escalationApprovers             = []
              primaryApprovers = [
                for a in(r.activation.approval.required ? r.activation.approval.approvers : []) : {
                  for ak, av in {
                    "@odata.type" = a.type == "user" ? "#microsoft.graph.singleUser" : "#microsoft.graph.groupMembers"
                    userId        = a.type == "user" ? lower(a.id) : null
                    groupId       = a.type == "group" ? lower(a.id) : null
                  } : ak => av if av != null
                }
              ]
            },
          ]
        }
      }
    } if r.activation == null ? false : r.activation.approval != null
  }

  # Assignments: how long an eligible or active assignment may last.
  assignment_expiration_rules = merge(
    {
      for k, r in local.settings : "${k}|Expiration_Admin_Eligibility" => {
        subject = k
        rule    = "Expiration_Admin_Eligibility"
        body = {
          for bk, bv in {
            "@odata.type"        = "#microsoft.graph.unifiedRoleManagementPolicyExpirationRule"
            id                   = "Expiration_Admin_Eligibility"
            isExpirationRequired = !r.eligible_assignment.allow_permanent
            maximumDuration      = r.eligible_assignment.maximum_duration
            target               = local.targets["Admin_Eligibility"]
          } : bk => bv if bv != null
        }
      } if r.eligible_assignment != null
    },
    {
      for k, r in local.settings : "${k}|Expiration_Admin_Assignment" => {
        subject = k
        rule    = "Expiration_Admin_Assignment"
        body = {
          for bk, bv in {
            "@odata.type"        = "#microsoft.graph.unifiedRoleManagementPolicyExpirationRule"
            id                   = "Expiration_Admin_Assignment"
            isExpirationRequired = try(r.active_assignment.allow_permanent, true) == false
            maximumDuration      = try(r.active_assignment.maximum_duration, null)
            target               = local.targets["Admin_Assignment"]
          } : bk => bv if bv != null
        }
      } if try(r.active_assignment.allow_permanent, null) != null || try(r.active_assignment.maximum_duration, null) != null
    },
  )

  # Assignments: what an administrator must do to make an active assignment.
  assignment_enablement_rules = {
    for k, r in local.settings : "${k}|Enablement_Admin_Assignment" => {
      subject = k
      rule    = "Enablement_Admin_Assignment"
      body = {
        "@odata.type" = "#microsoft.graph.unifiedRoleManagementPolicyEnablementRule"
        id            = "Enablement_Admin_Assignment"
        enabledRules = compact([
          try(r.active_assignment.require_mfa, false) == true ? "MultiFactorAuthentication" : "",
          try(r.active_assignment.require_justification, false) == true ? "Justification" : "",
        ])
        target = local.targets["Admin_Assignment"]
      }
    } if try(r.active_assignment.require_mfa, null) != null || try(r.active_assignment.require_justification, null) != null
  }

  # Notifications: one rule per event and recipient given.
  notification_rules = merge([
    for k, r in local.settings : {
      for n, s in r.notifications :
      "${k}|Notification_${local.notification_recipients[split(".", n)[1]]}_${local.notification_events[split(".", n)[0]]}" => {
        subject = k
        rule    = "Notification_${local.notification_recipients[split(".", n)[1]]}_${local.notification_events[split(".", n)[0]]}"
        body = {
          "@odata.type"              = "#microsoft.graph.unifiedRoleManagementPolicyNotificationRule"
          id                         = "Notification_${local.notification_recipients[split(".", n)[1]]}_${local.notification_events[split(".", n)[0]]}"
          notificationType           = "Email"
          recipientType              = local.notification_recipients[split(".", n)[1]]
          notificationLevel          = s.critical_only ? "Critical" : "All"
          isDefaultRecipientsEnabled = s.default_recipients
          notificationRecipients     = s.additional_recipients
          target                     = local.targets[local.notification_events[split(".", n)[0]]]
        }
      }
    }
  ]...)

  rules = merge(
    local.activation_expiration_rules,
    local.activation_enablement_rules,
    local.activation_context_rules,
    local.activation_approval_rules,
    local.assignment_expiration_rules,
    local.assignment_enablement_rules,
    local.notification_rules,
  )

  # Each one's rules in id order, which is also the order they are read back in.
  rule_ids = {
    for k, r in local.settings : k => sort([for rk, rv in local.rules : rv.rule if rv.subject == k])
  }
}

# The provider looks for these in every answer from Graph. An expression that also fits one that worked
# would send the call again, so each has to come after a status of 400 or more. One that names the
# RESPONSE itself is used as it is.
locals {
  retry_expressions = [
    for expression in coalesce(var.retry_error_message_regex, []) :
    strcontains(expression, "RESPONSE") ? expression : "(?s)RESPONSE [45][0-9]{2}: .*(?:${expression})"
  ]
  retry = length(local.retry_expressions) == 0 ? null : { error_message_regex = local.retry_expressions }
}
