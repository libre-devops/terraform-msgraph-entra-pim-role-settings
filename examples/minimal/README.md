<!--
  Header for the minimal example README. Edit this file, then run `just docs`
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

# Minimal example

The smallest valid call: one setting on one low-impact role. Eight hours is PIM's own default for
how long an activation lasts, so applying this to a tenant left at the defaults changes nothing,
while the plan still exercises both lookups and one rule. Needs Microsoft Graph's
`RoleManagementPolicy.ReadWrite.Directory` and `RoleManagement.Read.Directory`.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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

No inputs.

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_policy_ids"></a> [policy\_ids](#output\_policy\_ids) | Role to the PIM policy the module edits. |
| <a name="output_rules"></a> [rules](#output\_rules) | Role to the PIM rules the module writes. |
<!-- END_TF_DOCS -->
