locals {
  provider_id  = "murmur-logs"
  audience     = "//iam.googleapis.com/${google_iam_workload_identity_pool.reader.name}/providers/${local.provider_id}"
  view_project = split("/", var.log_view)[1]
}

resource "google_project_service" "reader" {
  for_each = toset(["iam.googleapis.com", "iamcredentials.googleapis.com", "logging.googleapis.com", "sts.googleapis.com"])

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}

resource "google_iam_workload_identity_pool" "reader" {
  project                   = var.project_id
  workload_identity_pool_id = var.name

  depends_on = [google_project_service.reader]
}

resource "google_iam_workload_identity_pool_provider" "reader" {
  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.reader.workload_identity_pool_id
  workload_identity_pool_provider_id = local.provider_id
  attribute_mapping                  = { "google.subject" = "assertion.sub" }

  attribute_condition = join(" && ", [
    "assertion.sub == ${jsonencode(local.subject)}",
    "assertion.workspace_id == ${jsonencode(var.workspace)}",
    "assertion.oidc_config == ${jsonencode(var.name)}",
  ])

  oidc {
    issuer_uri        = local.issuer
    allowed_audiences = [local.audience]
  }

  lifecycle {
    precondition {
      condition     = length(local.subject) <= 127
      error_message = "The full Google subject service_profile/TENANT_ID/SERVICE_PROFILE must be at most 127 characters; shorten service_profile."
    }
  }
}

resource "google_service_account" "reader" {
  project    = var.project_id
  account_id = var.name

  depends_on = [google_project_service.reader]
}

resource "google_service_account_iam_member" "federated_reader" {
  service_account_id = google_service_account.reader.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principal://iam.googleapis.com/${google_iam_workload_identity_pool.reader.name}/subject/${local.subject}"
}

resource "google_project_iam_member" "view_reader" {
  project = local.view_project
  role    = "roles/logging.viewAccessor"
  member  = google_service_account.reader.member

  condition {
    title      = "${var.name}-log-view-only"
    expression = "resource.name == ${jsonencode(var.log_view)}"
  }
}

resource "google_project_iam_custom_role" "quota_user" {
  project     = var.project_id
  role_id     = "murmurLogQuota_${replace(var.name, "-", "_")}"
  title       = "${var.name} log query quota"
  permissions = ["serviceusage.services.use"]
}

resource "google_project_iam_member" "quota_user" {
  project = var.project_id
  role    = google_project_iam_custom_role.quota_user.name
  member  = google_service_account.reader.member
}
