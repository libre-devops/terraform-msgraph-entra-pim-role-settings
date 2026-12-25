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
