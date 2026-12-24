# Groups made in the same apply: their ids, and so their PIM policies, are not known at plan.
terraform {
  required_version = ">= 1.9.0, < 2.0.0"

  required_providers {
    msgraph = {
      source  = "Microsoft/msgraph"
      version = ">= 0.6.0, < 1.0.0"
    }
  }
}

resource "terraform_data" "group" {
  input = "aaaaaaaa-0000-0000-0000-000000000001"
}

resource "terraform_data" "approvers" {
  input = "cccccccc-0000-0000-0000-000000000004"
}

module "pim" {
  source = "../../.."

  groups = {
    new = {
      group_id = terraform_data.group.output
      activation = {
        maximum_duration = "PT4H"
        require_mfa      = true
        approval         = { required = true, approvers = [{ type = "group", id = terraform_data.approvers.output }] }
      }
    }
  }

  roles = {
    "Reports Reader" = {
      activation = { approval = { required = true, approvers = [{ type = "group", id = terraform_data.approvers.output }] } }
    }
  }
}

output "group_rules" {
  description = "The rules written for the new group."
  value       = module.pim.group_rules
}

output "rules" {
  description = "The rules written for the directory role."
  value       = module.pim.rules
}
