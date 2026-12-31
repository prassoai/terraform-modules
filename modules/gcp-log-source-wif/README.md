# GCP WIF for Cloud Logging views

This module gives one Murmur service profile short-lived access to up to 50 existing
Cloud Logging views. Set each view's filter to the logs you want Murmur to read
before granting access.

```hcl
provider "google" {}

module "log_reader" {
  source = "git::https://github.com/prassoai/terraform-modules.git//modules/gcp-log-source-wif?ref=<tag-or-commit>"

  tenant_id       = "github_app/12345678"
  name            = "payments-audit"
  workspaces      = ["payments"]
  service_profile = "watchdog"
  project_id      = "acme-log-federation"
  log_views       = ["projects/acme-production/locations/global/buckets/application/views/payments-errors"]
}
```

Follow the steps to [apply Terraform and install the three Murmur catalog records](../../README.md#install-the-log-catalog-records).
The Terraform identity needs permission to enable APIs, create identities and
edit IAM in `project_id`, and permission to read and update IAM policies on the selected views. Use the
view's project ID in its resource name.

## Cloud permissions

The module creates a dedicated workload identity pool, provider, and service
account in `project_id`. It trusts the tenant's **Agents** issuer, uses the
provider URL as the audience, and requires the exact service-profile subject,
an explicitly selected workspace, and the OIDC config name. Only the matching federated principal can
impersonate this service account through the module's IAM binding. The full
subject `service_profile/TENANT_ID/SERVICE_PROFILE` must fit Google's
127-character limit.

The service account gets `roles/logging.viewAccessor` directly on each selected view. Views may be in different projects. A custom role in `project_id` grants only
`serviceusage.services.use` so Murmur can charge Cloud Logging requests to
that project. The module enables the IAM, IAM Credentials, STS, and Logging
APIs in the federation project and leaves them enabled on destroy. If the
project's APIs are enabled centrally, or you use multiple readers in the same
project, manage API enablement once and set `enable_apis = false` on readers
that should use the centrally managed services.

| Input | Purpose |
|---|---|
| `tenant_id` | Numeric GitHub organization identity in `github_app/ID` form |
| `name` | Unique GCP identity name and Murmur catalog name for all three records |
| `workspaces` | Non-empty set of existing Murmur workspaces |
| `service_profile` | Existing Murmur service profile authorized to query |
| `project_id` | GCP project for identities and Cloud Logging quota |
| `log_views` | Full resource names of 1 to 50 existing log views |
| `issuer_base_url` | HTTPS issuer origin, default `https://oidc.murmur.dev` |
| `enable_apis` | Manage API enablement in `project_id`, default `true` |

For use outside the generated YAML, the module exposes `issuer_url`,
`oidc_subject`, `oidc_audience`, `workload_identity_provider`, and
`service_account_email`.
