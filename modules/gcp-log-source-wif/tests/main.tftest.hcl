mock_provider "google" {
  mock_resource "google_iam_workload_identity_pool" {
    defaults = { name = "projects/123456789012/locations/global/workloadIdentityPools/payments-audit" }
  }
  mock_resource "google_iam_workload_identity_pool_provider" {
    defaults = { name = "projects/123456789012/locations/global/workloadIdentityPools/payments-audit/providers/murmur-logs" }
  }
  mock_resource "google_service_account" {
    defaults = {
      name   = "projects/federation-project/serviceAccounts/payments-audit@federation-project.iam.gserviceaccount.com"
      email  = "payments-audit@federation-project.iam.gserviceaccount.com"
      member = "serviceAccount:payments-audit@federation-project.iam.gserviceaccount.com"
    }
  }
  mock_resource "google_project_iam_custom_role" {
    defaults = { name = "projects/federation-project/roles/murmurLogQuota_payments_audit" }
  }
}

variables {
  tenant_id       = "github_app/12345"
  name            = "payments-audit"
  workspaces      = ["payments", "payments-review"]
  service_profile = "watchdog"
  project_id      = "federation-project"
  log_views = [
    "projects/logs-project/locations/global/buckets/payments/views/errors",
    "projects/other-project/locations/us/buckets/batch/views/jobs",
  ]
}

run "reader_trust_and_catalog_match" {
  command = apply

  assert {
    condition = (
      one(google_iam_workload_identity_pool_provider.reader.oidc).issuer_uri == "https://oidc.murmur.dev/agents/github_app/12345" &&
      one(one(google_iam_workload_identity_pool_provider.reader.oidc).allowed_audiences) == yamldecode(output.oidc_config_yaml).audience &&
      google_iam_workload_identity_pool_provider.reader.attribute_mapping["google.subject"] == "assertion.sub" &&
      google_iam_workload_identity_pool_provider.reader.attribute_condition == "assertion.sub == \"service_profile/github_app/12345/watchdog\" && assertion.workspace_id in [\"payments\",\"payments-review\"] && assertion.oidc_config == \"payments-audit\"" &&
      google_service_account_iam_member.federated_reader.role == "roles/iam.workloadIdentityUser" &&
      google_service_account_iam_member.federated_reader.member == "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/payments-audit/subject/service_profile/github_app/12345/watchdog"
    )
    error_message = "Only the configured tenant issuer, audience, workspace, OIDC config and service-profile subject may impersonate the reader."
  }

  assert {
    condition = (
      toset([for member in google_logging_log_view_iam_member.view_reader : "${member.parent}/locations/${member.location}/buckets/${member.bucket}/views/${member.name}"]) == var.log_views &&
      alltrue([for member in google_logging_log_view_iam_member.view_reader : member.role == "roles/logging.viewAccessor" && member.member == google_service_account.reader.member]) &&
      one(google_project_iam_custom_role.quota_user.permissions) == "serviceusage.services.use" &&
      google_project_iam_member.quota_user.project == "federation-project" &&
      google_project_iam_member.quota_user.member == google_service_account.reader.member &&
      google_project_iam_member.quota_user.role == google_project_iam_custom_role.quota_user.name
    )
    error_message = "Grant the dedicated service account access to the exact view and permission to consume API quota in the designated project."
  }

  assert {
    condition = (
      yamldecode(output.oidc_config_yaml).audience == "//iam.googleapis.com/${google_iam_workload_identity_pool_provider.reader.name}" &&
      yamldecode(output.oidc_config_yaml).subject == "OIDC_SUBJECT_OWNER" &&
      toset(yamldecode(output.oidc_config_yaml).claims) == toset(["OIDC_FACT_WORKSPACE_ID", "OIDC_FACT_OIDC_CONFIG"]) &&
      toset(yamldecode(output.oidc_config_yaml).workspaceUse.workspaces) == var.workspaces &&
      one(one(yamldecode(output.oidc_config_yaml).grants).inline.permissions) == "oidc-config.mint" &&
      yamldecode(output.log_connection_yaml).cloudLogging.workloadIdentityProvider == google_iam_workload_identity_pool_provider.reader.name &&
      yamldecode(output.log_connection_yaml).cloudLogging.serviceAccountEmail == google_service_account.reader.email &&
      yamldecode(output.log_connection_yaml).cloudLogging.quotaProject == "federation-project" &&
      yamldecode(output.log_connection_yaml).cloudLogging.oidcConfig == yamldecode(output.oidc_config_yaml).name &&
      yamldecode(output.log_source_yaml).connection == yamldecode(output.log_connection_yaml).name &&
      toset(yamldecode(output.log_source_yaml).cloudLogging.logViews) == var.log_views &&
      yamldecode(output.log_source_yaml).workspaceUse.scope == "WORKSPACE_USE_SCOPE_SELECTED" &&
      yamldecode(output.oidc_config_yaml).workspaceUse.scope == "WORKSPACE_USE_SCOPE_SELECTED" &&
      toset(yamldecode(output.log_source_yaml).workspaceUse.workspaces) == var.workspaces &&
      one(one(yamldecode(output.log_source_yaml).grants).users) == "service-profile:watchdog"
    )
    error_message = "The emitted OIDC config, connection and log source must agree with the Google Cloud trust and permissions."
  }
}

run "reject_wildcard_view" {
  command = plan
  variables {
    log_views = ["projects/logs-project/locations/global/buckets/payments/views/*"]
  }
  expect_failures = [var.log_views]
}

run "reject_reserved_catalog_name" {
  command = plan
  variables {
    name = "murmur-payments"
  }
  expect_failures = [var.name]
}

run "reject_subject_over_google_limit" {
  command = plan
  variables {
    tenant_id       = "github_app/${replace(format("%037d", 0), "0", "1")}"
    service_profile = replace(format("%063d", 0), "0", "a")
  }
  expect_failures = [google_iam_workload_identity_pool_provider.reader]
}

run "accept_subject_at_google_limit" {
  command = plan
  variables {
    tenant_id       = "github_app/${replace(format("%036d", 0), "0", "1")}"
    service_profile = replace(format("%063d", 0), "0", "a")
  }
}

run "centrally_managed_apis_and_fifty_views" {
  command = plan
  variables {
    enable_apis = false
    log_views   = [for n in range(50) : "projects/logs-project/locations/global/buckets/payments/views/view-${n}"]
  }
  assert {
    condition     = length(google_project_service.reader) == 0 && toset(keys(google_logging_log_view_iam_member.view_reader)) == var.log_views && toset(yamldecode(output.log_source_yaml).cloudLogging.logViews) == var.log_views
    error_message = "With centrally managed APIs, the module must still grant and emit all 50 exact views."
  }
}

run "reject_too_many_views" {
  command = plan
  variables {
    log_views = [for n in range(51) : "projects/logs-project/locations/global/buckets/payments/views/view-${n}"]
  }
  expect_failures = [var.log_views]
}

run "reject_invalid_catalog_workspace" {
  command = plan
  variables {
    workspaces = ["payments", "team/payments"]
  }
  expect_failures = [var.workspaces]
}

run "reject_invalid_catalog_service_profile" {
  command = plan
  variables {
    service_profile = "1watchdog"
  }
  expect_failures = [var.service_profile]
}
