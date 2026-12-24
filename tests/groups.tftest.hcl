# Plan-time tests for groups, with the provider mocked as in defaults.tftest.hcl. Groups share their
# rules with directory roles, so these pin what differs: how the policy is found, that a group and a
# role stay apart, and that the plan refuses the same bad settings.

mock_provider "msgraph" {}

override_data {
  target = data.msgraph_resource.role_definition
  values = {
    output = { id = "4a5d8f65-41da-4de4-8968-e035b65339cf" }
  }
}

override_data {
  target = data.msgraph_resource.policy_assignment
  values = {
    output = { policy_id = "DirectoryRole_00000000-0000-0000-0000-000000000001_11111111-1111-1111-1111-111111111111" }
  }
}

override_data {
  target = data.msgraph_resource.group_policy_assignment
  values = {
    output = { policy_id = "Group_aaaaaaaa-0000-0000-0000-000000000001_22222222-2222-2222-2222-222222222222" }
  }
}

run "members_of_a_group" {
  command = plan

  variables {
    groups = {
      soc_admins = {
        group_id = "AAAAAAAA-0000-0000-0000-000000000001"
        activation = {
          maximum_duration      = "PT4H"
          require_mfa           = true
          require_justification = true
          approval = {
            required  = true
            approvers = [{ type = "user", id = "bbbbbbbb-0000-0000-0000-000000000003" }]
          }
        }
        eligible_assignment = { allow_permanent = false, maximum_duration = "P180D" }
        active_assignment   = { allow_permanent = false, maximum_duration = "P15D" }
        notifications       = { "activated.admin" = { additional_recipients = ["soc@contoso.com"] } }
      }
    }
  }

  assert {
    condition     = data.msgraph_resource.group_policy_assignment["soc_admins"].query_parameters["$filter"][0] == "scopeId eq 'aaaaaaaa-0000-0000-0000-000000000001' and scopeType eq 'Group' and roleDefinitionId eq 'member'"
    error_message = "A group's policy should be looked up by its id in lower case, for its members unless told otherwise."
  }

  assert {
    condition     = contains(data.msgraph_resource.group_policy_assignment["soc_admins"].retry.error_message_regex, "ResourceNotFound")
    error_message = "The lookup should wait for a group made in the same apply, which Graph does not find at first."
  }

  assert {
    condition     = length(msgraph_update_resource.group) == 1 && length(msgraph_update_resource.this) == 0 && msgraph_update_resource.group["soc_admins"].url == "policies/roleManagementPolicies/Group_aaaaaaaa-0000-0000-0000-000000000001_22222222-2222-2222-2222-222222222222"
    error_message = "A group's rules should be written together, to the group's own policy."
  }

  assert {
    condition     = [for r in msgraph_update_resource.group["soc_admins"].body.rules : r if r.id == "Expiration_EndUser_Assignment"][0].isExpirationRequired == true && [for r in msgraph_update_resource.group["soc_admins"].body.rules : r if r.id == "Expiration_EndUser_Assignment"][0].maximumDuration == "PT4H"
    error_message = "An activation should have to expire, after the duration given."
  }

  assert {
    condition     = output.group_rules["soc_admins"] == tolist(["Approval_EndUser_Assignment", "AuthenticationContext_EndUser_Assignment", "Enablement_EndUser_Assignment", "Expiration_Admin_Assignment", "Expiration_Admin_Eligibility", "Expiration_EndUser_Assignment", "Notification_Admin_EndUser_Assignment"])
    error_message = "The group_rules output should list what is written for each group."
  }

  assert {
    condition     = length(output.rules) == 0 && length(output.policy_ids) == 0 && length(data.msgraph_resource.policy_assignment) == 0
    error_message = "A group should not appear among the directory roles."
  }
}

run "only_the_write_waits_for_a_new_group" {
  command = plan

  variables {
    groups = { new = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", activation = { maximum_duration = "PT1H" } } }
  }

  assert {
    condition     = length(regexall(msgraph_update_resource.group["new"].retry.error_message_regex[0], "PATCH https://graph.microsoft.com/v1.0/policies/roleManagementPolicies/Group_1_2\n----\nRESPONSE 404: 404 Not Found\nERROR CODE: ResourceNotFound\n")) == 1
    error_message = "A write Graph answers with 404 should be tried again."
  }

  assert {
    condition     = length(regexall(msgraph_update_resource.group["new"].retry.error_message_regex[0], "GET https://graph.microsoft.com/v1.0/policies/roleManagementPolicies/Group_1_2\n----\nRESPONSE 404: 404 Not Found\nERROR CODE: ResourceNotFound\n")) == 0
    error_message = "A read should not be, or every plan waits on a group that is gone."
  }
}

run "owners_of_a_group" {
  command = plan

  variables {
    groups = {
      soc_owners = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", role = "owner", activation = { maximum_duration = "PT1H" } }
    }
  }

  assert {
    condition     = endswith(data.msgraph_resource.group_policy_assignment["soc_owners"].query_parameters["$filter"][0], "roleDefinitionId eq 'owner'")
    error_message = "The owner role should look up the owners' policy."
  }

  assert {
    condition     = [for r in msgraph_update_resource.group["soc_owners"].body.rules : r.id] == ["Expiration_EndUser_Assignment"]
    error_message = "Only the activation duration was given, so only its rule should be written."
  }
}

run "a_group_and_a_role_with_one_name" {
  command = plan

  variables {
    roles  = { "Reports Reader" = { activation = { maximum_duration = "PT8H" } } }
    groups = { "Reports Reader" = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", activation = { maximum_duration = "PT2H" } } }
  }

  assert {
    condition     = [for r in msgraph_update_resource.this["Reports Reader"].body.rules : r if r.id == "Expiration_EndUser_Assignment"][0].maximumDuration == "PT8H" && [for r in msgraph_update_resource.group["Reports Reader"].body.rules : r if r.id == "Expiration_EndUser_Assignment"][0].maximumDuration == "PT2H"
    error_message = "A group labelled like a role should not take the role's place."
  }

  assert {
    condition     = strcontains(msgraph_update_resource.this["Reports Reader"].url, "/DirectoryRole_") && strcontains(msgraph_update_resource.group["Reports Reader"].url, "/Group_")
    error_message = "Each should be written to its own policy."
  }
}

run "a_group_graph_does_not_have_fails" {
  command = plan

  variables {
    groups = { gone = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", activation = { maximum_duration = "PT1H" } } }
  }

  override_data {
    target = data.msgraph_resource.group_policy_assignment
    values = {
      output = { policy_id = null }
    }
  }

  expect_failures = [data.msgraph_resource.group_policy_assignment]
}

run "group_id_that_is_a_name_fails" {
  command = plan
  variables {
    groups = { g = { group_id = "sg-soc-admins", activation = { maximum_duration = "PT1H" } } }
  }
  expect_failures = [var.groups]
}

run "unknown_role_in_a_group_fails" {
  command = plan
  variables {
    groups = { g = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", role = "guest", activation = { maximum_duration = "PT1H" } } }
  }
  expect_failures = [var.groups]
}

run "same_group_and_role_twice_fails" {
  command = plan
  variables {
    groups = { a = { group_id = "AAAAAAAA-0000-0000-0000-000000000001" }, b = { group_id = "aaaaaaaa-0000-0000-0000-000000000001" } }
  }
  expect_failures = [var.groups]
}

run "activation_longer_than_a_day_fails_for_a_group" {
  command = plan
  variables {
    groups = { g = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", activation = { maximum_duration = "PT25H" } } }
  }
  expect_failures = [var.groups]
}

run "activation_shorter_than_half_an_hour_fails_for_a_group" {
  command = plan
  variables {
    groups = { g = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", activation = { maximum_duration = "PT15M" } } }
  }
  expect_failures = [var.groups]
}

run "activation_in_days_fails_for_a_group" {
  command = plan
  variables {
    groups = { g = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", activation = { maximum_duration = "P1D" } } }
  }
  expect_failures = [var.groups]
}

run "mfa_and_context_together_fails_for_a_group" {
  command = plan
  variables {
    groups = { g = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", activation = { require_mfa = true, authentication_context = "c1" } } }
  }
  expect_failures = [var.groups]
}

run "bad_context_fails_for_a_group" {
  command = plan
  variables {
    groups = { g = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", activation = { authentication_context = "ctx1" } } }
  }
  expect_failures = [var.groups]
}

run "approval_without_approvers_fails_for_a_group" {
  command = plan
  variables {
    groups = { g = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", activation = { approval = { required = true } } } }
  }
  expect_failures = [var.groups]
}

run "bad_approver_fails_for_a_group" {
  command = plan
  variables {
    groups = { g = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", activation = { approval = { required = true, approvers = [{ type = "role", id = "bbbbbbbb-0000-0000-0000-000000000003" }] } } } }
  }
  expect_failures = [var.groups]
}

run "expiring_eligibility_without_duration_fails_for_a_group" {
  command = plan
  variables {
    groups = { g = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", eligible_assignment = { allow_permanent = false } } }
  }
  expect_failures = [var.groups]
}

run "expiring_active_assignment_without_duration_fails_for_a_group" {
  command = plan
  variables {
    groups = { g = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", active_assignment = { allow_permanent = false } } }
  }
  expect_failures = [var.groups]
}

run "bad_assignment_duration_fails_for_a_group" {
  command = plan
  variables {
    groups = { g = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", eligible_assignment = { allow_permanent = false, maximum_duration = "365 days" } } }
  }
  expect_failures = [var.groups]
}

run "bad_notification_key_fails_for_a_group" {
  command = plan
  variables {
    groups = { g = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", notifications = { "activated.everyone" = {} } } }
  }
  expect_failures = [var.groups]
}

run "bad_notification_recipient_fails_for_a_group" {
  command = plan
  variables {
    groups = { g = { group_id = "AAAAAAAA-0000-0000-0000-000000000001", notifications = { "activated.admin" = { additional_recipients = ["soc team"] } } } }
  }
  expect_failures = [var.groups]
}
