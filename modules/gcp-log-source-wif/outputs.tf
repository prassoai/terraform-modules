locals {
  issuer  = "${var.issuer_base_url}/agents/${var.tenant_id}"
  subject = "service_profile/${var.tenant_id}/${var.service_profile}"
  workspace_use = {
    scope      = "WORKSPACE_USE_SCOPE_SELECTED"
    workspaces = sort(tolist(var.workspaces))
  }
  grant_user = "service-profile:${var.service_profile}"
}

output "oidc_config_yaml" {
  description = "Murmur OIDC config to install before the log connection."
  value = yamlencode({
    name                     = var.name
    audience                 = local.audience
    subject                  = "OIDC_SUBJECT_OWNER"
    email                    = "OIDC_EMAIL_OMIT"
    lifetimeSeconds          = 900
    reuseMinRemainingSeconds = 60
    workspaceUse             = local.workspace_use
    grants                   = [{ users = [local.grant_user], inline = { permissions = ["oidc-config.mint"] } }]
    claims                   = ["OIDC_FACT_WORKSPACE_ID", "OIDC_FACT_OIDC_CONFIG"]
  })
}

output "log_connection_yaml" {
  description = "Murmur log connection to install after the OIDC config."
  value = yamlencode({
    name = var.name
    cloudLogging = {
      workloadIdentityProvider = google_iam_workload_identity_pool_provider.reader.name
      serviceAccountEmail      = google_service_account.reader.email
      quotaProject             = var.project_id
      oidcConfig               = var.name
    }
  })
}

output "log_source_yaml" {
  description = "Murmur log source to install after the log connection."
  value = yamlencode({
    name         = var.name
    connection   = var.name
    workspaceUse = local.workspace_use
    grants       = [{ users = [local.grant_user], inline = { permissions = ["log-source.use"] } }]
    cloudLogging = { logViews = sort(tolist(var.log_views)) }
  })
}

output "issuer_url" {
  description = "Tenant-specific Murmur Agents issuer trusted by the provider."
  value       = local.issuer
}

output "oidc_subject" {
  description = "Exact Owner subject accepted by the workload identity provider."
  value       = local.subject
}

output "oidc_audience" {
  description = "Exact audience accepted by the workload identity provider."
  value       = local.audience
}

output "service_account_email" {
  description = "Email of the service account the log connection impersonates."
  value       = google_service_account.reader.email
}

output "workload_identity_provider" {
  description = "Full workload identity pool provider resource name without the audience prefix."
  value       = google_iam_workload_identity_pool_provider.reader.name
}
