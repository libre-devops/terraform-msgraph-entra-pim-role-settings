module "pim_role_settings" {
  source = "../.."

  # The smallest valid call: one setting on one low-impact role. Eight hours is PIM's own default
  # for how long an activation lasts, so applying this to a tenant left at the defaults changes
  # nothing, and the plan still exercises the role lookup, the policy lookup and one rule.
  roles = {
    "Reports Reader" = {
      activation = { maximum_duration = "PT8H" }
    }
  }
}
