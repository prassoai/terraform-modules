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
  workspace       = "payments"
  service_profile = "watchdog"
  project_id      = "federation-project"
  log_view        = "projects/logs-project/locations/global/buckets/payments/views/errors"
}

run "reader_trust_and_catalog_match" {
  command = apply

  assert {
    condition = (
      one(google_iam_workload_identity_pool_provider.reader.oidc).issuer_uri == "https://oidc.murmur.dev/agents/github_app/12345" &&
      one(one(google_iam_workload_identity_pool_provider.reader.oidc).allowed_audiences) == yamldecode(output.oidc_config_yaml).audience &&
      google_iam_workload_identity_pool_provider.reader.attribute_mapping["google.subject"] == "assertion.sub" &&
      google_iam_workload_identity_pool_provider.reader.attribute_condition == "assertion.sub == \"service_profile/github_app/12345/watchdog\" && assertion.workspace_id == \"payments\" && assertion.oidc_config == \"payments-audit\"" &&
      google_service_account_iam_member.federated_reader.role == "roles/iam.workloadIdentityUser" &&
      google_service_account_iam_member.federated_reader.member == "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/payments-audit/subject/service_profile/github_app/12345/watchdog"
    )
    error_message = "Only the configured tenant issuer, audience, workspace, OIDC config and service-profile subject may impersonate the reader."
  }

  assert {
    condition = (
      google_project_iam_member.view_reader.project == "logs-project" &&
      google_project_iam_member.view_reader.member == google_service_account.reader.member &&
      google_project_iam_member.view_reader.role == "roles/logging.viewAccessor" &&
      one(google_project_iam_member.view_reader.condition).expression == "resource.name == \"projects/logs-project/locations/global/buckets/payments/views/errors\"" &&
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
      one(yamldecode(output.oidc_config_yaml).workspaceUse.workspaces) == "payments" &&
      one(one(yamldecode(output.oidc_config_yaml).grants).inline.permissions) == "oidc-config.mint" &&
      yamldecode(output.log_connection_yaml).cloudLogging.workloadIdentityProvider == google_iam_workload_identity_pool_provider.reader.name &&
      yamldecode(output.log_connection_yaml).cloudLogging.serviceAccountEmail == google_service_account.reader.email &&
      yamldecode(output.log_connection_yaml).cloudLogging.quotaProject == "federation-project" &&
      yamldecode(output.log_connection_yaml).cloudLogging.oidcConfig == yamldecode(output.oidc_config_yaml).name &&
      yamldecode(output.log_source_yaml).connection == yamldecode(output.log_connection_yaml).name &&
      one(yamldecode(output.log_source_yaml).cloudLogging.logViews) == "projects/logs-project/locations/global/buckets/payments/views/errors" &&
      yamldecode(output.log_source_yaml).workspaceUse.scope == "WORKSPACE_USE_SCOPE_SELECTED" &&
      yamldecode(output.oidc_config_yaml).workspaceUse.scope == "WORKSPACE_USE_SCOPE_SELECTED" &&
      one(yamldecode(output.log_source_yaml).workspaceUse.workspaces) == "payments" &&
      one(one(yamldecode(output.log_source_yaml).grants).users) == "service-profile:watchdog"
    )
    error_message = "The emitted OIDC config, connection and log source must agree with the Google Cloud trust and permissions."
  }
}

run "reject_wildcard_view" {
  command = plan
  variables {
    log_view = "projects/logs-project/locations/global/buckets/payments/views/*"
  }
  expect_failures = [var.log_view]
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
    service_profile = replace(format("%095d", 0), "0", "a")
  }
  expect_failures = [google_iam_workload_identity_pool_provider.reader]
}

run "accept_subject_at_google_limit" {
  command = plan
  variables {
    service_profile = replace(format("%094d", 0), "0", "a")
  }
}
