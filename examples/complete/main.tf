module "pim_role_settings" {
  source = "../.."

  # Every group of settings, on two low-impact roles. PIM settings cannot be deleted, so destroying
  # this example leaves them as applied: run it in a test tenant.
  roles = {
    "Message Center Reader" = {
      activation = {
        maximum_duration      = "PT2H"
        require_mfa           = true
        require_justification = true
        require_ticket        = false
        approval = {
          required  = var.approver_group_object_id != null
          approvers = var.approver_group_object_id == null ? [] : [{ type = "group", id = var.approver_group_object_id }]
        }
      }

      eligible_assignment = {
        allow_permanent  = false
        maximum_duration = "P365D"
      }

      active_assignment = {
        allow_permanent       = false
        maximum_duration      = "P30D"
        require_mfa           = true
        require_justification = true
      }

      notifications = {
        "activated.admin"         = { additional_recipients = var.notification_email == null ? [] : [var.notification_email] }
        "eligible_assigned.admin" = { critical_only = true }
      }
    }

    # An authentication context in place of MFA: conditional access decides what activating needs.
    "Reports Reader" = {
      activation = {
        maximum_duration       = "PT4H"
        authentication_context = "c1"
        require_justification  = true
      }
    }
  }

  api_version               = "v1.0"
  retry_error_message_regex = ["TooManyRequests"]

  timeouts = {
    create = "5m"
    delete = "5m"
    read   = "2m"
    update = "5m"
  }
}
