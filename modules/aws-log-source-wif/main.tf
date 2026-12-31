data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  region        = data.aws_region.current.id
  role_name     = "${var.name}-logs"
  issuer_path   = trimprefix(local.issuer, "https://")
  iam_prefix    = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}"
  audience      = "${local.iam_prefix}:role/${local.role_name}"
  oidc_provider = "${local.iam_prefix}:oidc-provider/${local.issuer_path}"
  log_group_arn = "arn:${data.aws_partition.current.partition}:logs:${local.region}:${data.aws_caller_identity.current.account_id}:log-group:${var.log_group_name}"
}

resource "aws_iam_openid_connect_provider" "reader" {
  count          = var.create_oidc_provider ? 1 : 0
  url            = local.issuer
  client_id_list = [local.audience]
}

resource "aws_iam_role" "reader" {
  name = local.role_name
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = var.create_oidc_provider ? aws_iam_openid_connect_provider.reader[0].arn : local.oidc_provider }
      Condition = { StringEquals = {
        "${local.issuer_path}:aud" = local.audience
        "${local.issuer_path}:sub" = local.subject
      } }
    }]
  })
}

resource "aws_iam_role_policy" "reader" {
  name = "filter-log-group"
  role = aws_iam_role.reader.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "logs:FilterLogEvents"
      Resource = "${local.log_group_arn}:*"
    }]
  })
}
