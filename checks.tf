# check blocks run after every plan and apply and warn, without blocking, when an invariant is
# broken. The hard rules are validations on var.roles and postconditions on the lookups.

# Advisory only: break-glass accounts hold Global Administrator as a permanent active assignment, so
# they work when PIM, MFA or conditional access does not. With permanent active assignments turned
# off for the role, a new or renewed break-glass assignment has to expire.
check "break_glass_can_stay_permanent" {
  assert {
    condition = alltrue([
      for k, r in var.roles : r.active_assignment == null ? true : !(local.role_definition_ids[k] == local.global_administrator_id && r.active_assignment.allow_permanent == false)
    ])
    error_message = "Global Administrator does not allow permanent active assignments, so a new or renewed break-glass assignment would expire. Keep active_assignment.allow_permanent true for Global Administrator unless your break-glass accounts get the role another way (advisory)."
  }
}
