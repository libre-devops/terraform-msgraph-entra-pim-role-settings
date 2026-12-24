<!--
  Header for the groups example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Groups example

A group for security operations admins, and what joining it takes. Becoming a member needs MFA and a
reason, and lasts four hours. Becoming an owner lasts one hour and also needs an approver, because an
owner decides who is a member. The groups are made in the same apply and start empty.

Set `eligible_member_object_id` to a user, or a group of users, to try it. They activate membership in
the Entra admin center, under **ID Governance > Privileged Identity Management > My roles > Groups**.

It runs as a service principal with these Microsoft Graph application permissions:

| Permission | For |
| ---------- | --- |
| `RoleManagementPolicy.ReadWrite.AzureADGroup` | the settings |
| `PrivilegedEligibilitySchedule.ReadWrite.AzureADGroup` | who is eligible |
| `Group.Create` and `Directory.Read.All` | the groups |

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0, < 2.0.0 |
| <a name="requirement_azuread"></a> [azuread](#requirement\_azuread) | >= 3.0.0, < 4.0.0 |
| <a name="requirement_msgraph"></a> [msgraph](#requirement\_msgraph) | >= 0.6.0, < 1.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azuread"></a> [azuread](#provider\_azuread) | >= 3.0.0, < 4.0.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_groups"></a> [groups](#module\_groups) | libre-devops/group/azuread | ~> 4.1 |
| <a name="module_pim_role_settings"></a> [pim\_role\_settings](#module\_pim\_role\_settings) | ../.. | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [azuread_client_config.current](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/data-sources/client_config) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_eligible_member_object_id"></a> [eligible\_member\_object\_id](#input\_eligible\_member\_object\_id) | Object id of a user, or of a group of users, who may become a member of the admins. Null leaves nobody eligible, so the example applies anywhere. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_group_rules"></a> [group\_rules](#output\_group\_rules) | Group label to the PIM rules the module writes. |
<!-- END_TF_DOCS -->
