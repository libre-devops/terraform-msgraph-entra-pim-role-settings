# The common case: a group, its approvers and its settings in one apply. The plan has to work out which
# rules to write before either group has an id.

mock_provider "msgraph" {}

override_data {
  target = module.pim.data.msgraph_resource.role_definition
  values = {
    output = { id = "4a5d8f65-41da-4de4-8968-e035b65339cf" }
  }
}

override_data {
  target = module.pim.data.msgraph_resource.policy_assignment
  values = {
    output = { policy_id = "DirectoryRole_00000000-0000-0000-0000-000000000001_11111111-1111-1111-1111-111111111111" }
  }
}

run "groups_made_in_the_same_apply" {
  command = plan

  module {
    source = "./tests/fixtures/new-group"
  }

  assert {
    condition     = output.group_rules["new"] == tolist(["Approval_EndUser_Assignment", "AuthenticationContext_EndUser_Assignment", "Enablement_EndUser_Assignment", "Expiration_EndUser_Assignment"])
    error_message = "A new group's rules should be known at plan, before the group exists."
  }

  assert {
    condition     = output.rules["Reports Reader"] == tolist(["Approval_EndUser_Assignment"])
    error_message = "A directory role should take an approver group that does not exist yet."
  }
}
