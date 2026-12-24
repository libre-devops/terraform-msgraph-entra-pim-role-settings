data "azuread_client_config" "current" {}

# The groups start empty: add the people who approve to the approvers. Set eligible_member_object_id
# to try the settings with somebody who may join the admins.
module "groups" {
  source  = "libre-devops/group/azuread"
  version = "~> 4.1"

  groups = {
    "sg-ldo-dev-pim-soc-admins" = {
      description = "Security operations admins. Membership is eligible only, through PIM for Groups."
      owners      = [data.azuread_client_config.current.object_id]
    }
    "sg-ldo-dev-pim-soc-approvers" = {
      description = "Approve who becomes an owner of the security operations admins."
      owners      = [data.azuread_client_config.current.object_id]
    }
  }

  eligible_group_assignments = var.eligible_member_object_id == null ? {} : {
    soc_admin = {
      group_key       = "sg-ldo-dev-pim-soc-admins"
      principal_id    = var.eligible_member_object_id
      assignment_type = "member"
      duration        = "P180D"
      justification   = "Eligible for the security operations admins."
    }
  }
}

module "pim_role_settings" {
  source = "../.."

  groups = {
    # What becoming a member takes.
    soc_admins = {
      group_id = module.groups.group_object_ids["sg-ldo-dev-pim-soc-admins"]

      activation = {
        maximum_duration      = "PT4H"
        require_mfa           = true
        require_justification = true
      }

      eligible_assignment = { allow_permanent = false, maximum_duration = "P180D" }
      active_assignment   = { allow_permanent = false, maximum_duration = "P15D", require_mfa = true, require_justification = true }

      notifications = {
        "eligible_assigned.admin" = { critical_only = true }
      }
    }

    # An owner decides who is a member, so becoming one also takes an approver.
    soc_admin_owners = {
      group_id = module.groups.group_object_ids["sg-ldo-dev-pim-soc-admins"]
      role     = "owner"

      activation = {
        maximum_duration      = "PT1H"
        require_mfa           = true
        require_justification = true
        approval = {
          required  = true
          approvers = [{ type = "group", id = module.groups.group_object_ids["sg-ldo-dev-pim-soc-approvers"] }]
        }
      }
    }
  }
}
