locals {
  provider_id = "murmur-logs"
  audience    = "//iam.googleapis.com/${google_iam_workload_identity_pool.reader.name}/providers/${local.provider_id}"
  attribute_condition = join(" && ", [
    "assertion.sub == ${jsonencode(local.subject)}",
    "assertion.workspace_id in ${jsonencode(local.workspace_use.workspaces)}",
    "assertion.oidc_config == ${jsonencode(var.name)}",
  ])
}

resource "google_project_service" "reader" {
  for_each = var.enable_apis ? toset(["iam.googleapis.com", "iamcredentials.googleapis.com", "logging.googleapis.com", "sts.googleapis.com"]) : toset([])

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

  attribute_condition = local.attribute_condition

  oidc {
    issuer_uri        = local.issuer
    allowed_audiences = [local.audience]
  }

  lifecycle {
    precondition {
      condition     = length(local.subject) <= 127
      error_message = "The full Google subject service_profile/TENANT_ID/SERVICE_PROFILE must be at most 127 characters; shorten service_profile."
    }

    precondition {
      condition     = length(local.attribute_condition) <= 4096
      error_message = "The Google attribute condition exceeds 4,096 characters; select fewer workspaces."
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

resource "google_logging_log_view_iam_member" "view_reader" {
  for_each = { for view in var.log_views : view => split("/", view) }
  parent   = "projects/${each.value[1]}"
  location = each.value[3]
  bucket   = each.value[5]
  name     = each.value[7]
  role     = "roles/logging.viewAccessor"
  member   = google_service_account.reader.member
}

resource "google_project_iam_custom_role" "quota_user" {
  project     = var.project_id
  role_id     = "murmurLogQuota_${replace(var.name, "-", "_")}"
  title       = "${var.name} log query quota"
  permissions = ["serviceusage.services.use"]

  depends_on = [google_project_service.reader]
}

resource "google_project_iam_member" "quota_user" {
  project = var.project_id
  role    = google_project_iam_custom_role.quota_user.name
  member  = google_service_account.reader.member
}
