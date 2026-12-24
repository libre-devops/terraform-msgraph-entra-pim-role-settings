# What PIM settings should ask for, for roles and for groups. In an HCP Terraform or Terraform Enterprise
# policy set they check the rules of every PIM policy written with msgraph_update_resource, whichever module or
# resource block it comes from. Rules a plan does not write are not checked, nor are rules changed one at a
# time through their own address.
policy {
  required_providers {
    msgraph = {
      source  = "Microsoft/msgraph"
      version = ">= 0.6.0, < 1.0.0"
    }
  }
}

resource_policy "msgraph_update_resource" "pim_activation_needs_strong_sign_in" {
  enforcement_level = "advisory"

  # Graph takes the address in any case, with a slash in front or not. Only the ids go into try: a new
  # approver group has no id in the plan yet, and with the whole list in try nothing would be known.
  filter = core::startswith(core::lower(core::trimprefix(attrs.url, "/")), "policies/rolemanagementpolicies/") ? core::contains(
    core::try(attrs.body.rules[*].id, []), "Enablement_EndUser_Assignment"
  ) : false

  locals {
    asks_for_mfa = core::anytrue([
      for rule in attrs.body.rules : core::try(core::contains(rule.enabledRules, "MultiFactorAuthentication"), false)
      if rule.id == "Enablement_EndUser_Assignment"
    ])
    asks_for_context = core::anytrue([
      for rule in attrs.body.rules : core::try(rule.isEnabled, false) == true
      if rule.id == "AuthenticationContext_EndUser_Assignment"
    ])
  }

  enforce {
    condition     = core::anytrue([local.asks_for_mfa, local.asks_for_context])
    error_message = "Put MultiFactorAuthentication in enabledRules of the rule Enablement_EndUser_Assignment (require_mfa in the Libre DevOps module), or use an authentication context whose Conditional Access policy asks for MFA, so that a stolen password is not enough to activate the role."
  }
}

resource_policy "msgraph_update_resource" "pim_active_assignments_expire" {
  enforcement_level = "advisory"

  filter = core::startswith(core::lower(core::trimprefix(attrs.url, "/")), "policies/rolemanagementpolicies/") ? core::contains(
    core::try(attrs.body.rules[*].id, []), "Expiration_Admin_Assignment"
  ) : false

  enforce {
    condition = core::alltrue([
      for rule in attrs.body.rules : core::try(rule.isExpirationRequired, false) == true
      if rule.id == "Expiration_Admin_Assignment"
    ])
    error_message = "Set isExpirationRequired to true in the rule Expiration_Admin_Assignment (allow_permanent to false in active_assignment in the Libre DevOps module), so that nobody holds the role for good. Ignore this for a role your break-glass accounts hold, such as Global Administrator."
  }
}
