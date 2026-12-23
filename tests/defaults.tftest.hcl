# Plan-time tests with a mocked msgraph provider: no cloud, no credentials. The two lookups are
# overridden with what Graph returns for a role, so the tests pin the rule bodies the module sends:
# only the rules behind the settings given, each with its derived type and target, and the plan
# refusing settings PIM would reject or that would weaken a role without anyone deciding to.

mock_provider "msgraph" {}

override_data {
  target = data.msgraph_resource.role_definition
  values = {
    output = { id = "62e90394-69f5-4237-9190-012177145e10" }
  }
}

override_data {
  target = data.msgraph_resource.policy_assignment
  values = {
    output = { policy_id = "DirectoryRole_00000000-0000-0000-0000-000000000001_11111111-1111-1111-1111-111111111111" }
  }
}

run "nothing_by_default" {
  command = plan

  assert {
    condition     = length(msgraph_update_resource.this) == 0 && length(data.msgraph_resource.policy_assignment) == 0
    error_message = "With no roles, nothing should be looked up or written."
  }
}

run "global_administrator_locked_down" {
  command = plan

  variables {
    roles = {
      "Global Administrator" = {
        activation = {
          maximum_duration       = "PT4H"
          authentication_context = "c1"
          require_justification  = true
          approval = {
            required  = true
            approvers = [{ type = "group", id = "AAAAAAAA-0000-0000-0000-000000000002" }]
          }
        }
        eligible_assignment = { allow_permanent = false, maximum_duration = "P365D" }
        active_assignment   = { allow_permanent = true, require_mfa = true, require_justification = true }
        notifications = {
          "activated.admin" = { additional_recipients = ["soc@contoso.com"] }
        }
      }
    }
  }

  assert {
    condition = [for r in msgraph_update_resource.this["Global Administrator"].body.rules : r.id] == [
      "Approval_EndUser_Assignment",
      "AuthenticationContext_EndUser_Assignment",
      "Enablement_Admin_Assignment",
      "Enablement_EndUser_Assignment",
      "Expiration_Admin_Assignment",
      "Expiration_Admin_Eligibility",
      "Expiration_EndUser_Assignment",
      "Notification_Admin_EndUser_Assignment",
    ]
    error_message = "Every rule behind the settings given should be written in one request, in id order, and no other."
  }

  assert {
    condition     = length(msgraph_update_resource.this) == 1 && msgraph_update_resource.this["Global Administrator"].url == "policies/roleManagementPolicies/DirectoryRole_00000000-0000-0000-0000-000000000001_11111111-1111-1111-1111-111111111111"
    error_message = "A role's rules should be written together, to the policy Entra assigned to the role."
  }

  assert {
    condition     = startswith(msgraph_update_resource.this["Global Administrator"].read_query_parameters["$expand"][0], "rules($filter=id eq 'Approval_EndUser_Assignment' or id eq 'AuthenticationContext_EndUser_Assignment' or ") && endswith(msgraph_update_resource.this["Global Administrator"].read_query_parameters["$expand"][0], ";$orderby=id)")
    error_message = "Only the rules written should be read back, in the same order."
  }

  assert {
    condition     = alltrue([for r in msgraph_update_resource.this["Global Administrator"].body.rules : r.target.operations == ["all"]])
    error_message = "A rule's target should name its operations as Graph returns them, or every plan shows a change."
  }

  assert {
    condition     = data.msgraph_resource.policy_assignment["Global Administrator"].query_parameters["$filter"][0] == "scopeId eq '/' and scopeType eq 'DirectoryRole' and roleDefinitionId eq '62e90394-69f5-4237-9190-012177145e10'"
    error_message = "The policy should be looked up by the role definition id the name resolved to."
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "Enablement_EndUser_Assignment"][0].enabledRules == tolist(["Justification"])
    error_message = "With an authentication context chosen, activation should require only the justification asked for, not MFA."
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "AuthenticationContext_EndUser_Assignment"][0].isEnabled == true && [for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "AuthenticationContext_EndUser_Assignment"][0].claimValue == "c1"
    error_message = "The authentication context rule should be on, with the context given."
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "Approval_EndUser_Assignment"][0].setting.approvalStages[0].primaryApprovers[0]["@odata.type"] == "#microsoft.graph.groupMembers" && [for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "Approval_EndUser_Assignment"][0].setting.approvalStages[0].primaryApprovers[0].groupId == "aaaaaaaa-0000-0000-0000-000000000002"
    error_message = "A group approver should be sent as groupMembers, with its id in lower case."
  }

  assert {
    condition     = !contains(keys([for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "Approval_EndUser_Assignment"][0].setting.approvalStages[0].primaryApprovers[0]), "userId")
    error_message = "A group approver should carry no userId."
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "Expiration_Admin_Eligibility"][0].isExpirationRequired == true && [for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "Expiration_Admin_Eligibility"][0].maximumDuration == "P365D"
    error_message = "Eligible assignments should have to expire, after the duration given."
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "Expiration_Admin_Assignment"][0].isExpirationRequired == false && !contains(keys([for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "Expiration_Admin_Assignment"][0]), "maximumDuration")
    error_message = "Permanent active assignments allowed should send no maximum duration."
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "Enablement_Admin_Assignment"][0].enabledRules == tolist(["MultiFactorAuthentication", "Justification"])
    error_message = "Active assignment should require justification and MFA."
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "Expiration_Admin_Eligibility"][0].target.caller == "Admin" && [for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "Expiration_Admin_Eligibility"][0].target.level == "Eligibility"
    error_message = "An eligibility rule should target the Admin caller at the Eligibility level."
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "Notification_Admin_EndUser_Assignment"][0].recipientType == "Admin" && [for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "Notification_Admin_EndUser_Assignment"][0].notificationLevel == "All" && [for r in msgraph_update_resource.this["Global Administrator"].body.rules : r if r.id == "Notification_Admin_EndUser_Assignment"][0].notificationRecipients == tolist(["soc@contoso.com"])
    error_message = "The activation alert should go to the admins, at every level, and to the extra recipient."
  }

  assert {
    condition     = output.rules["Global Administrator"] == tolist(sort(["Approval_EndUser_Assignment", "AuthenticationContext_EndUser_Assignment", "Enablement_Admin_Assignment", "Enablement_EndUser_Assignment", "Expiration_Admin_Assignment", "Expiration_Admin_Eligibility", "Expiration_EndUser_Assignment", "Notification_Admin_EndUser_Assignment"]))
    error_message = "The rules output should list what is written for each role."
  }
}

run "role_by_id_is_not_looked_up" {
  command = plan

  variables {
    roles = {
      "9B895D92-2CD3-44C7-9D02-A6AC2D5EA5C3" = { activation = { maximum_duration = "PT2H" } }
    }
  }

  assert {
    condition     = length(data.msgraph_resource.role_definition) == 0
    error_message = "A role given by id should not be looked up by name."
  }

  assert {
    condition     = endswith(data.msgraph_resource.policy_assignment["9B895D92-2CD3-44C7-9D02-A6AC2D5EA5C3"].query_parameters["$filter"][0], "roleDefinitionId eq '9b895d92-2cd3-44c7-9d02-a6ac2d5ea5c3'")
    error_message = "A role id should be used in lower case."
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["9B895D92-2CD3-44C7-9D02-A6AC2D5EA5C3"].body.rules : r.id] == ["Expiration_EndUser_Assignment"]
    error_message = "Only the activation duration was given, so only its rule should be written."
  }
}

run "choosing_mfa_turns_the_context_off" {
  command = plan

  variables {
    roles = {
      "Security Administrator" = { activation = { require_mfa = true } }
    }
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Security Administrator"].body.rules : r if r.id == "Enablement_EndUser_Assignment"][0].enabledRules == tolist(["MultiFactorAuthentication"])
    error_message = "Activation should require MFA and nothing else asked for."
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Security Administrator"].body.rules : r if r.id == "AuthenticationContext_EndUser_Assignment"][0].isEnabled == false && !contains(keys([for r in msgraph_update_resource.this["Security Administrator"].body.rules : r if r.id == "AuthenticationContext_EndUser_Assignment"][0]), "claimValue")
    error_message = "With MFA chosen, the authentication context rule should be written off, so an old context stops applying."
  }
}

run "user_approver_and_every_notification" {
  command = plan

  variables {
    roles = {
      "Exchange Administrator" = {
        activation = {
          approval = {
            required                       = true
            approvers                      = [{ type = "user", id = "bbbbbbbb-0000-0000-0000-000000000003" }]
            require_approver_justification = false
          }
        }
        notifications = {
          "eligible_assigned.admin"    = { critical_only = true }
          "eligible_assigned.assignee" = {}
          "eligible_assigned.approver" = { default_recipients = false }
          "active_assigned.admin"      = {}
          "active_assigned.assignee"   = {}
          "active_assigned.approver"   = {}
          "activated.admin"            = {}
          "activated.assignee"         = {}
          "activated.approver"         = {}
        }
      }
    }
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Exchange Administrator"].body.rules : r if r.id == "Approval_EndUser_Assignment"][0].setting.approvalStages[0].primaryApprovers[0].userId == "bbbbbbbb-0000-0000-0000-000000000003" && [for r in msgraph_update_resource.this["Exchange Administrator"].body.rules : r if r.id == "Approval_EndUser_Assignment"][0].setting.approvalStages[0].isApproverJustificationRequired == false
    error_message = "A user approver should be sent as singleUser with its id."
  }

  assert {
    condition     = length([for r in msgraph_update_resource.this["Exchange Administrator"].body.rules : r if startswith(r.id, "Notification_")]) == 9
    error_message = "Each of the nine notification rules should be writable."
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Exchange Administrator"].body.rules : r if r.id == "Notification_Admin_Admin_Eligibility"][0].notificationLevel == "Critical"
    error_message = "critical_only should send the Critical level."
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Exchange Administrator"].body.rules : r if r.id == "Notification_Approver_Admin_Eligibility"][0].isDefaultRecipientsEnabled == false
    error_message = "default_recipients false should turn the default recipients off."
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Exchange Administrator"].body.rules : r if r.id == "Notification_Requestor_EndUser_Assignment"][0].target.caller == "EndUser"
    error_message = "An activation notification should target the EndUser caller."
  }
}

run "approval_turned_off_sends_no_approvers" {
  command = plan

  variables {
    roles = {
      "Exchange Administrator" = { activation = { approval = { required = false, approvers = [{ type = "user", id = "bbbbbbbb-0000-0000-0000-000000000003" }] } } }
    }
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Exchange Administrator"].body.rules : r if r.id == "Approval_EndUser_Assignment"][0].setting.isApprovalRequired == false && length([for r in msgraph_update_resource.this["Exchange Administrator"].body.rules : r if r.id == "Approval_EndUser_Assignment"][0].setting.approvalStages[0].primaryApprovers) == 0
    error_message = "Approval turned off should send no approvers."
  }
}

run "unknown_role_name_fails_the_plan" {
  command = plan

  variables {
    roles = {
      "Global Admin" = { activation = { maximum_duration = "PT1H" } }
    }
  }

  override_data {
    target = data.msgraph_resource.role_definition
    values = {
      output = { id = null }
    }
  }

  expect_failures = [data.msgraph_resource.role_definition]
}

run "break_glass_warning" {
  command = plan

  variables {
    roles = {
      "62e90394-69f5-4237-9190-012177145e10" = { active_assignment = { allow_permanent = false, maximum_duration = "P180D" } }
    }
  }

  expect_failures = [check.break_glass_can_stay_permanent]
}

run "activation_longer_than_a_day_fails" {
  command = plan
  variables {
    roles = { "Global Administrator" = { activation = { maximum_duration = "PT25H" } } }
  }
  expect_failures = [var.roles]
}

run "activation_shorter_than_half_an_hour_fails" {
  command = plan
  variables {
    roles = { "Global Administrator" = { activation = { maximum_duration = "PT15M" } } }
  }
  expect_failures = [var.roles]
}

run "activation_in_days_fails" {
  command = plan
  variables {
    roles = { "Global Administrator" = { activation = { maximum_duration = "P1D" } } }
  }
  expect_failures = [var.roles]
}

run "mfa_and_context_together_fail" {
  command = plan
  variables {
    roles = { "Global Administrator" = { activation = { require_mfa = true, authentication_context = "c1" } } }
  }
  expect_failures = [var.roles]
}

run "bad_context_fails" {
  command = plan
  variables {
    roles = { "Global Administrator" = { activation = { authentication_context = "ctx1" } } }
  }
  expect_failures = [var.roles]
}

run "approval_without_approvers_fails" {
  command = plan
  variables {
    roles = { "Global Administrator" = { activation = { approval = { required = true } } } }
  }
  expect_failures = [var.roles]
}

run "bad_approver_fails" {
  command = plan
  variables {
    roles = { "Global Administrator" = { activation = { approval = { required = true, approvers = [{ type = "role", id = "bbbbbbbb-0000-0000-0000-000000000003" }] } } } }
  }
  expect_failures = [var.roles]
}

run "expiring_eligibility_without_duration_fails" {
  command = plan
  variables {
    roles = { "Global Administrator" = { eligible_assignment = { allow_permanent = false } } }
  }
  expect_failures = [var.roles]
}

run "expiring_active_assignment_without_duration_fails" {
  command = plan
  variables {
    roles = { "Global Administrator" = { active_assignment = { allow_permanent = false } } }
  }
  expect_failures = [var.roles]
}

run "bad_assignment_duration_fails" {
  command = plan
  variables {
    roles = { "Global Administrator" = { eligible_assignment = { allow_permanent = false, maximum_duration = "365 days" } } }
  }
  expect_failures = [var.roles]
}

run "bad_notification_key_fails" {
  command = plan
  variables {
    roles = { "Global Administrator" = { notifications = { "activated.everyone" = {} } } }
  }
  expect_failures = [var.roles]
}

run "bad_notification_recipient_fails" {
  command = plan
  variables {
    roles = { "Global Administrator" = { notifications = { "activated.admin" = { additional_recipients = ["soc team"] } } } }
  }
  expect_failures = [var.roles]
}

run "activation_bounds_are_accepted" {
  command = plan

  variables {
    roles = {
      "Global Administrator"   = { activation = { maximum_duration = "PT30M" } }
      "Security Administrator" = { activation = { maximum_duration = "PT24H" } }
      "Exchange Administrator" = { activation = { maximum_duration = "PT1H30M" }, eligible_assignment = { allow_permanent = false, maximum_duration = "P6M" }, active_assignment = { allow_permanent = false, maximum_duration = "P1Y" } }
    }
  }

  override_data {
    target = data.msgraph_resource.role_definition["Exchange Administrator"]
    values = {
      output = { id = "29232cdf-9323-42fd-ade2-1d097af3e4de" }
    }
  }

  assert {
    condition     = length(flatten([for k, p in msgraph_update_resource.this : [for r in p.body.rules : r.id]])) == 5
    error_message = "Half an hour, a day, an hour and a half, and month and year durations should all be accepted."
  }
}
