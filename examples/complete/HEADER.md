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
