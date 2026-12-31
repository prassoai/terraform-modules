# GCP WIF for one Cloud Logging view

This module gives one Murmur service profile short-lived access to one existing
Cloud Logging view. Set the view's filter to the logs you want Murmur to read
before granting access.

```hcl
provider "google" {}

module "log_reader" {
  source = "git::https://github.com/prassoai/terraform-modules.git//modules/gcp-log-source-wif?ref=<tag-or-commit>"

  tenant_id       = "github_app/12345678"
  name            = "payments-audit"
  workspace       = "payments"
  service_profile = "watchdog"
  project_id      = "acme-log-federation"
  log_view        = "projects/acme-production/locations/global/buckets/application/views/payments-errors"
}
```

After applying, [install the three Murmur catalog records](../../README.md#install-the-log-catalog-records).
The Terraform identity needs permission to enable APIs, create identities and
edit IAM in `project_id`, and to add a conditional IAM binding in the project
containing the view. Use the view's project ID in its resource name.

## Cloud permissions

The module creates a dedicated workload identity pool, provider, and service
account in `project_id`. It trusts the tenant's **Agents** issuer, uses the
provider URL as the audience, and requires the exact service-profile subject,
workspace, and OIDC config name. Only the matching federated principal can
impersonate this service account through the module's IAM binding. The full
subject `service_profile/TENANT_ID/SERVICE_PROFILE` must fit Google's
127-character limit.

The service account gets `roles/logging.viewAccessor` with an exact
`resource.name` condition for the specified view. The view may be in a
different project. A custom role in `project_id` grants only
`serviceusage.services.use` so Murmur can charge Cloud Logging requests to
that project. The module enables the IAM, IAM Credentials, STS, and Logging
APIs in the federation project and leaves them enabled on destroy.

| Input | Purpose |
|---|---|
| `tenant_id` | Numeric GitHub organization identity in `github_app/ID` form |
| `name` | Unique GCP identity name and Murmur catalog name for all three records |
| `workspace` | Existing Murmur workspace that can use the reader |
| `service_profile` | Existing Murmur service profile authorized to query |
| `project_id` | GCP project for identities and Cloud Logging quota |
| `log_view` | Full resource name of one existing log view |
| `issuer_base_url` | HTTPS issuer origin, default `https://oidc.murmur.dev` |
