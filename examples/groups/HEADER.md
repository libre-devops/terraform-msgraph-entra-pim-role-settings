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
