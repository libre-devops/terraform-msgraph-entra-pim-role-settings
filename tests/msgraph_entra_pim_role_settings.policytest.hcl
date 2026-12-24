policytest {
  targets = ["msgraph_entra_pim_role_settings.policy.hcl"]
}

locals {
  policy = "policies/roleManagementPolicies/DirectoryRole_00000000-0000-0000-0000-000000000000_11111111-1111-1111-1111-111111111111"
}

resource "msgraph_update_resource" "mfa_and_expiry" {
  attrs = {
    url = local.policy
    body = {
      rules = [
        { id = "Enablement_EndUser_Assignment", enabledRules = ["MultiFactorAuthentication", "Justification"] },
        { id = "AuthenticationContext_EndUser_Assignment", isEnabled = false },
        { id = "Expiration_Admin_Assignment", isExpirationRequired = true, maximumDuration = "P30D" },
      ]
    }
  }
}

# With an authentication context, its Conditional Access policy says what is asked for, so the module turns
# the MFA rule off beside it.
resource "msgraph_update_resource" "authentication_context" {
  attrs = {
    url = local.policy
    body = {
      rules = [
        { id = "Enablement_EndUser_Assignment", enabledRules = ["Justification"] },
        { id = "AuthenticationContext_EndUser_Assignment", isEnabled = true, claimValue = "c1" },
      ]
    }
  }
}

resource "msgraph_update_resource" "justification_only" {
  expect_failure = true
  attrs = {
    url = local.policy
    body = {
      rules = [
        { id = "Enablement_EndUser_Assignment", enabledRules = ["Justification"] },
        { id = "AuthenticationContext_EndUser_Assignment", isEnabled = false },
      ]
    }
  }
}

resource "msgraph_update_resource" "permanent_active_assignments" {
  expect_failure = true
  attrs = {
    url  = local.policy
    body = { rules = [{ id = "Expiration_Admin_Assignment", isExpirationRequired = false }] }
  }
}

# What a rule leaves out is off. A slash before the address makes no difference.
resource "msgraph_update_resource" "rules_with_nothing_in_them" {
  expect_failure = true
  attrs = {
    url = "/${local.policy}"
    body = {
      rules = [
        { id = "Enablement_EndUser_Assignment", enabledRules = null },
        { id = "AuthenticationContext_EndUser_Assignment" },
      ]
    }
  }
}

resource "msgraph_update_resource" "expiry_with_only_a_duration" {
  expect_failure = true
  attrs = {
    url  = "/${local.policy}"
    body = { rules = [{ id = "Expiration_Admin_Assignment", maximumDuration = "P30D" }] }
  }
}

# Settings the caller leaves out are not written, and not checked.
resource "msgraph_update_resource" "notifications_only" {
  attrs = {
    url  = local.policy
    body = { rules = [{ id = "Notification_Admin_Admin_Eligibility", notificationLevel = "All" }] }
  }
}

# Other Graph resources are left alone.
resource "msgraph_update_resource" "something_else" {
  attrs = {
    url  = "policies/authorizationPolicy"
    body = { rules = [{ id = "Expiration_Admin_Assignment", isExpirationRequired = false }] }
  }
}
