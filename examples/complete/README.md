<!--
  Header for the complete example README. Edit this file, then run `just docs`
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

# Complete example

Every group of settings on two low-impact roles: activation with MFA, justification and an
optional approver group, assignment expiry, notifications, and an authentication context in place
of MFA. PIM settings cannot be deleted, so destroying the example leaves them as applied: run it in
a test tenant. Set `approver_group_object_id` to try approval, and `notification_email` to add a
recipient.

To see how it behaves:

1. Apply it, and plan again: no changes. Each role is one resource, with all its rules in one request.
2. Change `maximum_duration` to `PT1H` and `require_ticket` to `true` for Message Center Reader. The
   plan changes that one role, and the apply leaves its other rules alone.
3. Change the activation duration in the admin center, and plan: Terraform shows it and puts it back.
4. Before you destroy it, write the settings you want to keep: destroying leaves the last ones.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0, < 2.0.0 |
| <a name="requirement_msgraph"></a> [msgraph](#requirement\_msgraph) | >= 0.6.0, < 1.0.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_pim_role_settings"></a> [pim\_role\_settings](#module\_pim\_role\_settings) | ../.. | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_approver_group_object_id"></a> [approver\_group\_object\_id](#input\_approver\_group\_object\_id) | Object id of a group whose members approve activating Message Center Reader. Null leaves approval off, so the example applies anywhere. | `string` | `null` | no |
| <a name="input_notification_email"></a> [notification\_email](#input\_notification\_email) | An extra address for the activation alert. Null sends it to the default recipients only. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_policy_ids"></a> [policy\_ids](#output\_policy\_ids) | Role to the PIM policy the module edits. |
| <a name="output_role_definition_ids"></a> [role\_definition\_ids](#output\_role\_definition\_ids) | Role to its role definition id. |
| <a name="output_rules"></a> [rules](#output\_rules) | Role to the PIM rules the module writes. |
<!-- END_TF_DOCS -->
