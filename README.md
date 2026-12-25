<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform MSGraph Entra PIM Role Settings

Microsoft Entra **PIM settings for directory roles and groups as code**: how long an activation
lasts, what it needs (MFA or an authentication context, a justification, a ticket, an approver), how
long assignments may last, and who is told, written to the PIM policy of each role or group through
Microsoft Graph with the
[Microsoft/msgraph](https://registry.terraform.io/providers/Microsoft/msgraph/latest) provider.

[![CI](https://github.com/libre-devops/terraform-msgraph-entra-pim-role-settings/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-msgraph-entra-pim-role-settings/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-msgraph-entra-pim-role-settings?sort=semver&label=release)](https://github.com/libre-devops/terraform-msgraph-entra-pim-role-settings/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-msgraph-entra-pim-role-settings)](./LICENSE)

---

The `azuread` provider has no PIM policy for directory roles, so the rules that decide what
activating Global Administrator takes are usually set by hand in the admin center and never reviewed
again. It has one for groups, with [a fault worth knowing](#groups). This module puts both in code
beside the assignments themselves
([terraform-azuread-role-assignment](https://github.com/libre-devops/terraform-azuread-role-assignment))
and conditional access
([terraform-azuread-conditional-access](https://github.com/libre-devops/terraform-azuread-conditional-access)).

---

## Usage

```hcl
module "pim_role_settings" {
  source = "libre-devops/entra-pim-role-settings/msgraph"

  roles = {
    "Global Administrator" = {
      activation = {
        maximum_duration       = "PT4H"
        authentication_context = "c1"      # or require_mfa = true
        require_justification  = true
        approval = {
          required  = true
          approvers = [{ type = "group", id = "00000000-0000-0000-0000-000000000000" }]
        }
      }
      eligible_assignment = { allow_permanent = false, maximum_duration = "P365D" }
      active_assignment   = { allow_permanent = true, require_mfa = true, require_justification = true }
      notifications = {
        "activated.admin" = { additional_recipients = ["soc@example.com"] }
      }
    }
  }
}
```

A role is named by its display name, as Entra shows it, or by its role definition id. The settings are
the admin center's own:

| Setting | Admin center | PIM rule |
| ------- | ------------ | -------- |
| `activation.maximum_duration` | Activation maximum duration | `Expiration_EndUser_Assignment` |
| `activation.require_mfa`, `require_justification`, `require_ticket` | On activation, require | `Enablement_EndUser_Assignment` |
| `activation.authentication_context` | On activation, require: authentication context | `AuthenticationContext_EndUser_Assignment` |
| `activation.approval` | Require approval to activate | `Approval_EndUser_Assignment` |
| `eligible_assignment` | Allow permanent eligible assignment, expire after | `Expiration_Admin_Eligibility` |
| `active_assignment.allow_permanent`, `maximum_duration` | Allow permanent active assignment, expire after | `Expiration_Admin_Assignment` |
| `active_assignment.require_mfa`, `require_justification` | Require MFA and justification on active assignment | `Enablement_Admin_Assignment` |
| `notifications` | Send notifications when members are assigned or activate | `Notification_*` (nine rules) |

## Groups

A group has one PIM policy for its members and another for its owners, so each is an entry of its own
in `groups`. The settings are the ones above:

```hcl
module "pim_role_settings" {
  source = "libre-devops/entra-pim-role-settings/msgraph"

  groups = {
    soc_admins = {
      group_id            = module.groups.group_object_ids["sg-ldo-prd-soc-admins"]
      activation          = { maximum_duration = "PT4H", require_mfa = true, require_justification = true }
      eligible_assignment = { allow_permanent = false, maximum_duration = "P180D" }
    }
    soc_admin_owners = {
      group_id   = module.groups.group_object_ids["sg-ldo-prd-soc-admins"]
      role       = "owner"
      activation = { maximum_duration = "PT1H", require_mfa = true }
    }
  }
}
```

The group can be made in the same apply, before anyone is eligible for it. Who is eligible is set with
[terraform-azuread-group](https://github.com/libre-devops/terraform-azuread-group), as
[`examples/groups`](./examples/groups) does.

That module can write these settings too, through `azuread_group_role_management_policy`. Use one or
the other for a group. Up to `azuread` 3.10.0, setting the maximum activation time there switches off
`isExpirationRequired` in the policy, which this module always sends as on
([fix](https://github.com/hashicorp/terraform-provider-azuread/pull/2020)). Only what the policy says
is wrong: Entra keeps to the maximum and still refuses an activation with no end.

## Left out means left alone

Settings you leave out are left as they are in the tenant, so the module can take over a few at a
time. The settings that belong together, such as what an activation requires, are written together: if
you give one, the others you leave out are turned off. MFA, justification and a ticket on activation are one rule, so `require_mfa = true` on
its own turns off a justification someone set by hand. The authentication context is written with
them, because the admin center offers MFA and a context as one choice: moving from one to the other
turns the old one off.

## What the plan refuses

- an activation shorter than 30 minutes or longer than 24 hours, the admin center's range
- MFA and an authentication context together, and a context that is not `c1` to `c99`
- approval with no approvers: for a directory role PIM would fall back to the Privileged Role
  Administrators and Global Administrators, and for a group there is no fallback, so the module makes
  you name who approves
- an approver that is not a user or group object id
- assignments that must expire, with no duration to expire after
- a duration that is not ISO 8601, a notification that is not `<event>.<recipient>`, and an extra
  recipient that is not an email address
- a role name Entra does not have, and a role or group with no PIM policy
- a group id that is not an object id, a group role other than `member` or `owner`, and two entries for
  the same group and role

It warns, without failing, when Global Administrator stops allowing permanent active assignments:
break-glass accounts hold the role that way, so they work when PIM, MFA or conditional access does
not.

## Before you use it

- **Destroy leaves the settings.** A PIM rule can be changed, never created or deleted, so removing
  a role from `roles` or a group from `groups`, or destroying the stack, leaves its rules as last
  written. To go back to PIM's defaults, write them before you remove it. A group deleted with the
  stack takes its settings with it.
- **Some groups have no PIM:** groups with dynamic membership, and groups synced from on-premises.
- **An authentication context is not checked.** Graph accepts a context the tenant has not defined,
  such as `c1` in a tenant with none. Create the context, and the conditional access policy behind
  it, before you ask for it here.
- **Permissions:** for directory roles, Microsoft Graph's `RoleManagementPolicy.ReadWrite.Directory`,
  and `RoleManagement.Read.Directory` to look roles up by name. `RoleManagement.ReadWrite.Directory`
  alone covers both, and much more besides. For groups, `RoleManagementPolicy.ReadWrite.AzureADGroup`.
- **Run it as a service principal.** The Azure CLI cannot get these permissions for a signed-in person,
  whatever their role, and Graph answers `PermissionScopeNotGranted`.
- **Changes in the admin center are overwritten.** The next plan shows a change made by hand to a
  rule the module writes, and the apply undoes it.

## How Graph behaves

Found on a live tenant in December 2026. The module works round all of it.

| What Graph does | What you see | What the module does |
| --------------- | ------------ | -------------------- |
| Loses changes to a role's rules that arrive together | Every change answers 200, and most are not kept | Sends all of a role's rules in one request |
| Returns what activation needs in an order of its own | A change on every plan | Sends MFA, justification and ticket in that order |
| Returns a rule's operations as `all`, where its reference shows `All` | A change on every plan | Sends `all` |
| Does not find a new group's PIM policy for its first few seconds | `ResourceNotFound` when the group is made in the same apply | Tries the lookup and the first write again, for a few minutes |
| Shows the same placeholder policy for every new group. The first write, or the first eligible member, gives the group its own, under another id | A change on the second plan, and an error when it is applied | Keeps the address it first wrote to, which Graph still answers |
| Stores `isExpirationRequired` as false when a maximum activation time is sent without it | The maximum is set, and `isExpirationRequired` reads false. An activation with no end is still refused (tested on a group) | Sends `isExpirationRequired` as true with it |

## Examples

- [`examples/minimal`](./examples/minimal) - one setting on one low-impact role, PIM's own default,
  so applying it to a tenant at the defaults changes nothing.
- [`examples/complete`](./examples/complete) - every kind of setting on two low-impact roles,
  with an optional approver group and notification address.
- [`examples/groups`](./examples/groups) - a group made in the same apply, and what becoming a member
  or an owner of it takes.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `pim_activation_needs_strong_sign_in` | `msgraph_update_resource` | Put MultiFactorAuthentication in `enabledRules` of the rule Enablement_EndUser_Assignment (`require_mfa` in the Libre DevOps module), or use an authentication context whose Conditional Access policy asks for MFA, so that a stolen password is not enough to activate the role. |
| `pim_active_assignments_expire` | `msgraph_update_resource` | Set `isExpirationRequired` to true in the rule Expiration_Admin_Assignment (`allow_permanent` to false in `active_assignment` in the Libre DevOps module), so that nobody holds the role for good. Ignore this for a role your break-glass accounts hold, such as Global Administrator. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform policies and
their tests; needs tfpolicy), and `just docs`. Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Both the file and this table are reviewed
in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0, < 2.0.0 |
| <a name="requirement_msgraph"></a> [msgraph](#requirement\_msgraph) | >= 0.6.0, < 1.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_msgraph"></a> [msgraph](#provider\_msgraph) | >= 0.6.0, < 1.0.0 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [msgraph_update_resource.group](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/resources/update_resource) | resource |
| [msgraph_update_resource.this](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/resources/update_resource) | resource |
| [terraform_data.group](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |
| [msgraph_resource.group_policy_assignment](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/data-sources/resource) | data source |
| [msgraph_resource.policy_assignment](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/data-sources/resource) | data source |
| [msgraph_resource.role_definition](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/data-sources/resource) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_api_version"></a> [api\_version](#input\_api\_version) | Microsoft Graph API version for every call. PIM for Microsoft Entra roles is in v1.0. | `string` | `"v1.0"` | no |
| <a name="input_groups"></a> [groups](#input\_groups) | PIM for Groups settings, keyed by a label of your choosing. Each entry sets the rules for becoming a<br/>member, or an owner, of one group, which can be made in the same apply. As with roles, settings left<br/>out are left as they are in the tenant.<br/><br/>- group\_id: the group's object id. PIM does not manage groups with dynamic membership or groups<br/>  synced from on-premises.<br/>- role: member (the default) or owner.<br/>- activation, eligible\_assignment, active\_assignment and notifications: the same as in roles, except<br/>  that PIM for Groups has no default approvers. | <pre>map(object({<br/>    group_id = string<br/>    role     = optional(string, "member")<br/>    activation = optional(object({<br/>      maximum_duration       = optional(string)<br/>      require_mfa            = optional(bool)<br/>      authentication_context = optional(string)<br/>      require_justification  = optional(bool)<br/>      require_ticket         = optional(bool)<br/>      approval = optional(object({<br/>        required                       = bool<br/>        approvers                      = optional(list(object({ type = string, id = string })), [])<br/>        require_approver_justification = optional(bool, true)<br/>      }))<br/>    }))<br/>    eligible_assignment = optional(object({<br/>      allow_permanent  = bool<br/>      maximum_duration = optional(string)<br/>    }))<br/>    active_assignment = optional(object({<br/>      allow_permanent       = optional(bool)<br/>      maximum_duration      = optional(string)<br/>      require_mfa           = optional(bool)<br/>      require_justification = optional(bool)<br/>    }))<br/>    notifications = optional(map(object({<br/>      default_recipients    = optional(bool, true)<br/>      additional_recipients = optional(list(string), [])<br/>      critical_only         = optional(bool, false)<br/>    })), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_retry_error_message_regex"></a> [retry\_error\_message\_regex](#input\_retry\_error\_message\_regex) | Regular expressions for errors from Graph to retry on, beyond the ones the provider always retries<br/>(408, 429 and 5xx). Null or an empty list retries only those. Each is looked for in the status, the<br/>error code and the message of an answer that failed, such as "does not exist". One that fits a 404<br/>makes a refresh of something deleted outside Terraform wait until the read timeout. | `list(string)` | `null` | no |
| <a name="input_roles"></a> [roles](#input\_roles) | PIM settings for Microsoft Entra directory roles, keyed by the role's display name (such as<br/>Global Administrator) or its role definition id. Every role already has a PIM policy, and this<br/>module edits its rules. Settings left out are left as they are in the tenant, except that the<br/>requirements of an activation or of an active assignment are written together: give one, and those<br/>left out are off.<br/><br/>- activation: what an eligible member must do to activate the role.<br/>  - maximum\_duration: how long an activation lasts, from PT30M to PT24H.<br/>  - require\_mfa, authentication\_context (such as c1), require\_justification and require\_ticket:<br/>    the requirements on activation. MFA and an authentication context are one choice, as the<br/>    admin center offers them, so set at most one.<br/>  - approval: required (bool), approvers (each { type = user or group, id = object id }) and<br/>    require\_approver\_justification (default true). Approval needs at least one approver: left<br/>    empty, PIM falls back to the Privileged Role Administrators and Global Administrators, and the<br/>    module makes you name who approves.<br/>- eligible\_assignment: allow\_permanent (bool) and maximum\_duration, an ISO 8601 duration such as<br/>  P365D, needed when permanent eligibility is not allowed.<br/>- active\_assignment: allow\_permanent, maximum\_duration, require\_mfa and require\_justification.<br/>- notifications: keyed `<event>.<recipient>`, where event is eligible\_assigned, active\_assigned or<br/>  activated, and recipient is admin, assignee or approver. Each takes default\_recipients (default<br/>  true), additional\_recipients (email addresses) and critical\_only (default false). | <pre>map(object({<br/>    activation = optional(object({<br/>      maximum_duration       = optional(string)<br/>      require_mfa            = optional(bool)<br/>      authentication_context = optional(string)<br/>      require_justification  = optional(bool)<br/>      require_ticket         = optional(bool)<br/>      approval = optional(object({<br/>        required                       = bool<br/>        approvers                      = optional(list(object({ type = string, id = string })), [])<br/>        require_approver_justification = optional(bool, true)<br/>      }))<br/>    }))<br/>    eligible_assignment = optional(object({<br/>      allow_permanent  = bool<br/>      maximum_duration = optional(string)<br/>    }))<br/>    active_assignment = optional(object({<br/>      allow_permanent       = optional(bool)<br/>      maximum_duration      = optional(string)<br/>      require_mfa           = optional(bool)<br/>      require_justification = optional(bool)<br/>    }))<br/>    notifications = optional(map(object({<br/>      default_recipients    = optional(bool, true)<br/>      additional_recipients = optional(list(string), [])<br/>      critical_only         = optional(bool, false)<br/>    })), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Timeouts for each rule's create, read, update and delete, as Go durations such as 5m. Unset keys use the provider's defaults. | <pre>object({<br/>    create = optional(string)<br/>    delete = optional(string)<br/>    read   = optional(string)<br/>    update = optional(string)<br/>  })</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_group_rules"></a> [group\_rules](#output\_group\_rules) | Map of group label to the ids of the PIM rules this module writes for it. A rule not listed is left as it is in the tenant. |
| <a name="output_policy_ids"></a> [policy\_ids](#output\_policy\_ids) | Map of role (as given) to the id of the PIM policy whose rules the module edits. |
| <a name="output_role_definition_ids"></a> [role\_definition\_ids](#output\_role\_definition\_ids) | Map of role (as given) to its role definition id: looked up for a display name, as given for an id. |
| <a name="output_rules"></a> [rules](#output\_rules) | Map of role (as given) to the ids of the PIM rules this module writes for it. A rule not listed is left as it is in the tenant. |
<!-- END_TF_DOCS -->
