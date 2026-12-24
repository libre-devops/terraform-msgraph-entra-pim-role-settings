# A new group shows a placeholder policy, and the first write gives it one of its own under another id.
# These runs share one state, as a first apply and later plans do.

mock_provider "msgraph" {}

variables {
  groups = { admins = { group_id = "aaaaaaaa-0000-0000-0000-000000000001", activation = { maximum_duration = "PT4H" } } }
}

run "first_apply" {
  command = apply

  override_data {
    target = data.msgraph_resource.group_policy_assignment
    values = {
      output = { policy_id = "Group_aaaaaaaa-0000-0000-0000-000000000001_placeholder" }
    }
  }

  assert {
    condition     = endswith(msgraph_update_resource.group["admins"].url, "_placeholder")
    error_message = "The first write should go to the policy Graph shows."
  }
}

run "the_address_stays" {
  command = plan

  override_data {
    target = data.msgraph_resource.group_policy_assignment
    values = {
      output = { policy_id = "Group_aaaaaaaa-0000-0000-0000-000000000001_its-own" }
    }
  }

  assert {
    condition     = endswith(msgraph_update_resource.group["admins"].url, "_placeholder")
    error_message = "The next plan should keep the address, or it shows a change and the apply fails."
  }
}

run "another_group_has_another_address" {
  command = plan

  variables {
    groups = { admins = { group_id = "bbbbbbbb-0000-0000-0000-000000000002", activation = { maximum_duration = "PT4H" } } }
  }

  override_data {
    target = data.msgraph_resource.group_policy_assignment
    values = {
      output = { policy_id = "Group_bbbbbbbb-0000-0000-0000-000000000002_its-own" }
    }
  }

  assert {
    condition     = msgraph_update_resource.group["admins"].url == "policies/roleManagementPolicies/Group_bbbbbbbb-0000-0000-0000-000000000002_its-own"
    error_message = "Pointing an entry at another group should write to that group's policy."
  }
}
