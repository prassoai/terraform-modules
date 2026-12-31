# AWS WIF for one CloudWatch log group

This module gives one Murmur service profile short-lived access to one existing
CloudWatch Logs group. Use a dedicated group for the logs you want Murmur to
read. CloudWatch grants apply to the whole group.

```hcl
provider "aws" {
  region = "us-east-1"
}

module "log_reader" {
  source = "git::https://github.com/prassoai/terraform-modules.git//modules/aws-log-source-wif?ref=<tag-or-commit>"

  tenant_id       = "github_app/12345678"
  name            = "payments-audit"
  workspace       = "payments"
  service_profile = "watchdog"
  log_group_name  = "/apps/payments"
}
```

After applying, [install the three Murmur catalog records](../../README.md#install-the-log-catalog-records).
The AWS provider selects the account and region containing the group.

## Cloud permissions

The role trusts the tenant's **Agents** issuer, the exact Owner subject
`service_profile/TENANT_ID/SERVICE_PROFILE`, and an audience equal to the role
ARN. Keep that audience exclusive to the emitted OIDC config. The module grants
only `logs:FilterLogEvents` on the exact group ARN with the CloudWatch IAM
`:*` suffix. The generated Murmur records restrict minting and querying to
the selected workspace. AWS IAM enforces the signed issuer, audience, and
subject. Workspace selection is enforced by Murmur.

AWS allows one IAM OIDC provider per issuer URL in an account. If you already
manage that provider, set `create_oidc_provider = false` and add this module's
`oidc_audience` output to the provider's client ID list. The module also returns
`oidc_provider_url` to identify the registration. To use multiple readers with
one issuer and account, manage that provider and its audiences centrally, and
set `create_oidc_provider = false` on each reader.

| Input | Purpose |
|---|---|
| `tenant_id` | Numeric GitHub organization identity in `github_app/ID` form |
| `name` | Unique reader name and Murmur catalog name for all three records |
| `workspace` | Existing Murmur workspace that can use the reader |
| `service_profile` | Existing Murmur service profile authorized to query |
| `log_group_name` | Exact group in the AWS provider's account and region |
| `issuer_base_url` | HTTPS issuer origin, default `https://oidc.murmur.dev` |
| `create_oidc_provider` | Manage the account's issuer registration, default `true` |
