locals {
  issuer  = "${var.issuer_base_url}/agents/${var.tenant_id}"
  subject = "service_profile/${var.tenant_id}/${var.service_profile}"
  workspace_use = {
    scope      = "WORKSPACE_USE_cloudwatch = { logGroups = [var.log_group_name] }_SELECTED"
    workspaces = [var.workspace]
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
  })
}

output "log_connection_yaml" {
  description = "Murmur log connection to install after the OIDC config."
  value = yamlencode({
    name = var.name
    cloudwatch = {
      roleArn    = aws_iam_role.reader.arn
      region     = local.region
      oidcConfig = var.name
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
    cloudwatch   = { logGroups = [var.log_group_name] }
  })
}

output "oidc_provider_url" {
  description = "Issuer URL of the IAM OIDC provider used by this role."
  value       = local.issuer
}

output "oidc_audience" {
  description = "Exact audience to register on the IAM OIDC provider when managing it outside this module."
  value       = local.audience
}
