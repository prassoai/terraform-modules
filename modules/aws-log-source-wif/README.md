# AWS WIF for CloudWatch log groups

This module gives one Murmur service profile short-lived access to a
set of up to 50 existing CloudWatch Logs groups in one account and region.
CloudWatch grants apply to the whole group, so select groups that contain only
the logs the service profile should be able to read.

```hcl
provider "aws" {
  region = "us-east-1"
}

module "log_reader" {
  source = "git::https://github.com/prassoai/terraform-modules.git//modules/aws-log-source-wif?ref=<tag-or-commit>"

  tenant_id       = "github_app/12345678"
  name            = "payments-audit"
  workspaces      = ["payments"]
  service_profile = "watchdog"
  log_group_names = ["/apps/payments"]
}
```

Follow the steps to [apply Terraform and install the three Murmur catalog records](../../README.md#install-the-log-catalog-records).
The AWS provider selects the account and region containing the group.

## Cloud permissions

The role trusts the tenant's **Agents** issuer, the exact Owner subject
`service_profile/TENANT_ID/SERVICE_PROFILE`, and an audience equal to the role
ARN. Keep that audience exclusive to the emitted OIDC config. The module grants
only `logs:FilterLogEvents` on the exact group ARNs with the CloudWatch IAM
`:*` suffix. The module splits large lists across managed policies to stay
within IAM policy size limits. The generated Murmur records restrict minting and querying to
the selected workspaces. AWS IAM enforces the signed issuer, audience, and
subject. Murmur enforces workspace selection.

AWS allows one IAM OIDC provider per issuer URL in an account. If you already
manage that provider, set `create_oidc_provider = false` and add this module's
`oidc_audience` output to the provider's client ID list. The module also returns
`issuer_url` to identify the registration. To use multiple readers with
one issuer and account, manage that provider and its audiences centrally, and
set `create_oidc_provider = false` on each reader.

| Input | Purpose |
|---|---|
| `tenant_id` | Numeric GitHub organization identity in `github_app/ID` form |
| `name` | Unique reader name and Murmur catalog name for all three records |
| `workspaces` | Non-empty set of existing Murmur workspaces |
| `service_profile` | Existing Murmur service profile authorized to query |
| `log_group_names` | 1 to 50 exact groups in the AWS provider's account and region |
| `issuer_base_url` | HTTPS issuer origin, default `https://oidc.murmur.dev` |
| `create_oidc_provider` | Manage the account's issuer registration, default `true` |
| `role_path` | IAM role path, default `/`. The full role ARN is the OIDC audience and must fit IAM's 255-character limit. |
| `permissions_boundary_arn` | Optional IAM managed policy ARN limiting the role's effective permissions |
| `tags` | Optional tags for IAM resources created by the module |

For use outside the generated YAML, the module exposes `issuer_url`,
`oidc_subject`, `oidc_audience`, `oidc_provider_arn`, and `role_arn`.
