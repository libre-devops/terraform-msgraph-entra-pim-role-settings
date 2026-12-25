variable "api_version" {
  description = "Microsoft Graph API version for every call. PIM for Microsoft Entra roles is in v1.0."
  type        = string
  default     = "v1.0"

  validation {
    condition     = contains(["beta", "v1.0"], var.api_version)
    error_message = "api_version must be beta or v1.0."
  }
}

variable "groups" {
  description = <<DESC
PIM for Groups settings, keyed by a label of your choosing. Each entry sets the rules for becoming a
member, or an owner, of one group, which can be made in the same apply. As with roles, settings left
out are left as they are in the tenant.

- group_id: the group's object id. PIM does not manage groups with dynamic membership or groups
  synced from on-premises.
- role: member (the default) or owner.
- activation, eligible_assignment, active_assignment and notifications: the same as in roles, except
  that PIM for Groups has no default approvers.
DESC
  type = map(object({
    group_id = string
    role     = optional(string, "member")
    activation = optional(object({
      maximum_duration       = optional(string)
      require_mfa            = optional(bool)
      authentication_context = optional(string)
      require_justification  = optional(bool)
      require_ticket         = optional(bool)
      approval = optional(object({
        required                       = bool
        approvers                      = optional(list(object({ type = string, id = string })), [])
        require_approver_justification = optional(bool, true)
      }))
    }))
    eligible_assignment = optional(object({
      allow_permanent  = bool
      maximum_duration = optional(string)
    }))
    active_assignment = optional(object({
      allow_permanent       = optional(bool)
      maximum_duration      = optional(string)
      require_mfa           = optional(bool)
      require_justification = optional(bool)
    }))
    notifications = optional(map(object({
      default_recipients    = optional(bool, true)
      additional_recipients = optional(list(string), [])
      critical_only         = optional(bool, false)
    })), {})
  }))
  default = {}

  validation {
    condition     = alltrue([for k, g in var.groups : can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", g.group_id))])
    error_message = "Each groups entry needs group_id, the group's object id, a GUID."
  }

  validation {
    condition     = alltrue([for k, g in var.groups : contains(["member", "owner"], g.role)])
    error_message = "groups role must be member or owner."
  }

  validation {
    condition     = length(distinct([for k, g in var.groups : lower("${g.group_id}|${g.role}")])) == length(var.groups)
    error_message = "Two groups entries set the rules for the same group and role, and would undo each other. Put them in one entry."
  }

  validation {
    condition = alltrue([
      for k, g in var.groups : try(g.activation.maximum_duration, null) == null || (
        can(regex("^PT([0-9]+H)?([0-9]+M)?$", g.activation.maximum_duration)) &&
        try(g.activation.maximum_duration != "PT", false) &&
        try(
          tonumber(coalesce(regex("^PT(?:([0-9]+)H)?(?:([0-9]+)M)?$", g.activation.maximum_duration)[0], "0")) * 60 +
          tonumber(coalesce(regex("^PT(?:([0-9]+)H)?(?:([0-9]+)M)?$", g.activation.maximum_duration)[1], "0")) >= 30 &&
          tonumber(coalesce(regex("^PT(?:([0-9]+)H)?(?:([0-9]+)M)?$", g.activation.maximum_duration)[0], "0")) * 60 +
          tonumber(coalesce(regex("^PT(?:([0-9]+)H)?(?:([0-9]+)M)?$", g.activation.maximum_duration)[1], "0")) <= 1440,
          false
        )
      )
    ])
    error_message = "activation.maximum_duration must be hours and minutes from PT30M to PT24H, such as PT8H or PT1H30M, the range the admin center allows."
  }

  validation {
    condition = alltrue([
      for k, g in var.groups : !(try(g.activation.require_mfa, null) == true && try(g.activation.authentication_context, null) != null)
    ])
    error_message = "activation sets both require_mfa and authentication_context. The admin center offers them as one choice: an authentication context brings its own MFA through conditional access, so set one."
  }

  validation {
    condition = alltrue([
      for k, g in var.groups : try(g.activation.authentication_context, null) == null || can(regex("^c([1-9]|[1-9][0-9])$", g.activation.authentication_context))
    ])
    error_message = "activation.authentication_context must be an authentication context id, c1 to c99."
  }

  validation {
    condition = alltrue([
      for k, g in var.groups : try(g.activation.approval.required, false) == false || try(length(g.activation.approval.approvers) > 0, false)
    ])
    error_message = "activation.approval is required with no approvers. PIM for Groups has no default approvers, so name the users or groups who approve."
  }

  validation {
    condition = alltrue(flatten([
      for k, g in var.groups : [
        for a in try(g.activation.approval.approvers, []) :
        contains(["user", "group"], a.type) && can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", a.id))
      ]
    ]))
    error_message = "Each approver must be { type = user or group, id = the object id, a GUID }."
  }

  validation {
    condition = alltrue(flatten([
      for k, g in var.groups : [
        for d in compact([try(g.eligible_assignment.maximum_duration, ""), try(g.active_assignment.maximum_duration, "")]) :
        can(regex("^P([0-9]+Y)?([0-9]+M)?([0-9]+W)?([0-9]+D)?(T([0-9]+H)?([0-9]+M)?([0-9]+S)?)?$", d)) && d != "P" && !endswith(d, "T")
      ]
    ]))
    error_message = "eligible_assignment.maximum_duration and active_assignment.maximum_duration must be ISO 8601 durations, such as P365D or P6M."
  }

  validation {
    condition = alltrue([
      for k, g in var.groups : try(g.eligible_assignment.allow_permanent, true) || try(g.eligible_assignment.maximum_duration, null) != null
    ])
    error_message = "eligible_assignment does not allow permanent eligibility, so it needs maximum_duration: how long an eligible assignment may last."
  }

  validation {
    condition = alltrue([
      for k, g in var.groups : try(g.active_assignment.allow_permanent, true) != false || try(g.active_assignment.maximum_duration, null) != null
    ])
    error_message = "active_assignment does not allow permanent active assignments, so it needs maximum_duration: how long an active assignment may last."
  }

  validation {
    condition = alltrue(flatten([
      for k, g in var.groups : [
        for n in keys(g.notifications) :
        contains(["eligible_assigned", "active_assigned", "activated"], try(split(".", n)[0], "")) &&
        contains(["admin", "assignee", "approver"], try(split(".", n)[1], "")) &&
        length(split(".", n)) == 2
      ]
    ]))
    error_message = "notifications keys must be <event>.<recipient>: event is eligible_assigned, active_assigned or activated, and recipient is admin, assignee or approver."
  }

  validation {
    condition = alltrue(flatten([
      for k, g in var.groups : [
        for n, s in g.notifications : [for e in s.additional_recipients : can(regex("^[^@[:space:]]+@[^@[:space:]]+\\.[^@[:space:]]+$", e))]
      ]
    ]))
    error_message = "notifications additional_recipients must be email addresses."
  }
}

variable "retry_error_message_regex" {
  description = <<DESC
Regular expressions for errors from Graph to retry on, beyond the ones the provider always retries
(408, 429 and 5xx). Null or an empty list retries only those. Each is looked for in the status, the
error code and the message of an answer that failed, such as "does not exist". One that fits a 404
makes a refresh of something deleted outside Terraform wait until the read timeout.
DESC
  type        = list(string)
  default     = null
}

variable "roles" {
  description = <<DESC
PIM settings for Microsoft Entra directory roles, keyed by the role's display name (such as
Global Administrator) or its role definition id. Every role already has a PIM policy, and this
module edits its rules. Settings left out are left as they are in the tenant, except that the
requirements of an activation or of an active assignment are written together: give one, and those
left out are off.

- activation: what an eligible member must do to activate the role.
  - maximum_duration: how long an activation lasts, from PT30M to PT24H.
  - require_mfa, authentication_context (such as c1), require_justification and require_ticket:
    the requirements on activation. MFA and an authentication context are one choice, as the
    admin center offers them, so set at most one.
  - approval: required (bool), approvers (each { type = user or group, id = object id }) and
    require_approver_justification (default true). Approval needs at least one approver: left
    empty, PIM falls back to the Privileged Role Administrators and Global Administrators, and the
    module makes you name who approves.
- eligible_assignment: allow_permanent (bool) and maximum_duration, an ISO 8601 duration such as
  P365D, needed when permanent eligibility is not allowed.
- active_assignment: allow_permanent, maximum_duration, require_mfa and require_justification.
- notifications: keyed `<event>.<recipient>`, where event is eligible_assigned, active_assigned or
  activated, and recipient is admin, assignee or approver. Each takes default_recipients (default
  true), additional_recipients (email addresses) and critical_only (default false).
DESC
  type = map(object({
    activation = optional(object({
      maximum_duration       = optional(string)
      require_mfa            = optional(bool)
      authentication_context = optional(string)
      require_justification  = optional(bool)
      require_ticket         = optional(bool)
      approval = optional(object({
        required                       = bool
        approvers                      = optional(list(object({ type = string, id = string })), [])
        require_approver_justification = optional(bool, true)
      }))
    }))
    eligible_assignment = optional(object({
      allow_permanent  = bool
      maximum_duration = optional(string)
    }))
    active_assignment = optional(object({
      allow_permanent       = optional(bool)
      maximum_duration      = optional(string)
      require_mfa           = optional(bool)
      require_justification = optional(bool)
    }))
    notifications = optional(map(object({
      default_recipients    = optional(bool, true)
      additional_recipients = optional(list(string), [])
      critical_only         = optional(bool, false)
    })), {})
  }))
  default = {}

  validation {
    condition = alltrue([
      for k, r in var.roles : try(r.activation.maximum_duration, null) == null || (
        can(regex("^PT([0-9]+H)?([0-9]+M)?$", r.activation.maximum_duration)) &&
        try(r.activation.maximum_duration != "PT", false) &&
        try(
          tonumber(coalesce(regex("^PT(?:([0-9]+)H)?(?:([0-9]+)M)?$", r.activation.maximum_duration)[0], "0")) * 60 +
          tonumber(coalesce(regex("^PT(?:([0-9]+)H)?(?:([0-9]+)M)?$", r.activation.maximum_duration)[1], "0")) >= 30 &&
          tonumber(coalesce(regex("^PT(?:([0-9]+)H)?(?:([0-9]+)M)?$", r.activation.maximum_duration)[0], "0")) * 60 +
          tonumber(coalesce(regex("^PT(?:([0-9]+)H)?(?:([0-9]+)M)?$", r.activation.maximum_duration)[1], "0")) <= 1440,
          false
        )
      )
    ])
    error_message = "activation.maximum_duration must be hours and minutes from PT30M to PT24H, such as PT8H or PT1H30M, the range the admin center allows."
  }

  validation {
    condition = alltrue([
      for k, r in var.roles : !(try(r.activation.require_mfa, null) == true && try(r.activation.authentication_context, null) != null)
    ])
    error_message = "activation sets both require_mfa and authentication_context. The admin center offers them as one choice: an authentication context brings its own MFA through conditional access, so set one."
  }

  validation {
    condition = alltrue([
      for k, r in var.roles : try(r.activation.authentication_context, null) == null || can(regex("^c([1-9]|[1-9][0-9])$", r.activation.authentication_context))
    ])
    error_message = "activation.authentication_context must be an authentication context id, c1 to c99."
  }

  validation {
    condition = alltrue([
      for k, r in var.roles : try(r.activation.approval.required, false) == false || try(length(r.activation.approval.approvers) > 0, false)
    ])
    error_message = "activation.approval is required with no approvers. Left empty, PIM falls back to the Privileged Role Administrators and Global Administrators; name the users or groups who approve."
  }

  validation {
    condition = alltrue(flatten([
      for k, r in var.roles : [
        for a in try(r.activation.approval.approvers, []) :
        contains(["user", "group"], a.type) && can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", a.id))
      ]
    ]))
    error_message = "Each approver must be { type = user or group, id = the object id, a GUID }."
  }

  validation {
    condition = alltrue(flatten([
      for k, r in var.roles : [
        for d in compact([try(r.eligible_assignment.maximum_duration, ""), try(r.active_assignment.maximum_duration, "")]) :
        can(regex("^P([0-9]+Y)?([0-9]+M)?([0-9]+W)?([0-9]+D)?(T([0-9]+H)?([0-9]+M)?([0-9]+S)?)?$", d)) && d != "P" && !endswith(d, "T")
      ]
    ]))
    error_message = "eligible_assignment.maximum_duration and active_assignment.maximum_duration must be ISO 8601 durations, such as P365D or P6M."
  }

  validation {
    condition = alltrue([
      for k, r in var.roles : try(r.eligible_assignment.allow_permanent, true) || try(r.eligible_assignment.maximum_duration, null) != null
    ])
    error_message = "eligible_assignment does not allow permanent eligibility, so it needs maximum_duration: how long an eligible assignment may last."
  }

  validation {
    condition = alltrue([
      for k, r in var.roles : try(r.active_assignment.allow_permanent, true) != false || try(r.active_assignment.maximum_duration, null) != null
    ])
    error_message = "active_assignment does not allow permanent active assignments, so it needs maximum_duration: how long an active assignment may last."
  }

  validation {
    condition = alltrue(flatten([
      for k, r in var.roles : [
        for n in keys(r.notifications) :
        contains(["eligible_assigned", "active_assigned", "activated"], try(split(".", n)[0], "")) &&
        contains(["admin", "assignee", "approver"], try(split(".", n)[1], "")) &&
        length(split(".", n)) == 2
      ]
    ]))
    error_message = "notifications keys must be <event>.<recipient>: event is eligible_assigned, active_assigned or activated, and recipient is admin, assignee or approver."
  }

  validation {
    condition = alltrue(flatten([
      for k, r in var.roles : [
        for n, s in r.notifications : [for e in s.additional_recipients : can(regex("^[^@[:space:]]+@[^@[:space:]]+\\.[^@[:space:]]+$", e))]
      ]
    ]))
    error_message = "notifications additional_recipients must be email addresses."
  }
}

variable "timeouts" {
  description = "Timeouts for each rule's create, read, update and delete, as Go durations such as 5m. Unset keys use the provider's defaults."
  type = object({
    create = optional(string)
    delete = optional(string)
    read   = optional(string)
    update = optional(string)
  })
  default = {}
}
