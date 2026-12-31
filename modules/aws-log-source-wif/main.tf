data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  region        = data.aws_region.current.id
  role_name     = "${var.name}-logs"
  issuer_path   = trimprefix(local.issuer, "https://")
  iam_prefix    = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}"
  audience      = "${local.iam_prefix}:role${var.role_path}${local.role_name}"
  oidc_provider = "${local.iam_prefix}:oidc-provider/${local.issuer_path}"
  log_group_arns = [for name in sort(tolist(var.log_group_names)) :
    "arn:${data.aws_partition.current.partition}:logs:${local.region}:${data.aws_caller_identity.current.account_id}:log-group:${name}:*"
  ]
  # Eight maximum-length group ARNs fit under IAM's 6,144-character managed policy limit.
  log_group_policies = { for i, arns in chunklist(local.log_group_arns, 8) : tostring(i + 1) => arns }
}

resource "aws_iam_openid_connect_provider" "reader" {
  count          = var.create_oidc_provider ? 1 : 0
  url            = local.issuer
  client_id_list = [local.audience]
  tags           = var.tags
}

resource "aws_iam_role" "reader" {
  name                 = local.role_name
  path                 = var.role_path
  permissions_boundary = var.permissions_boundary_arn
  tags                 = var.tags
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

  lifecycle {
    precondition {
      condition     = length(local.audience) <= 255
      error_message = "The role ARN is also the IAM OIDC audience and must be at most 255 characters; shorten role_path or name."
    }
  }
}

resource "aws_iam_policy" "reader" {
  for_each = local.log_group_policies
  name     = "${local.role_name}-filter-${each.key}"
  tags     = var.tags
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "logs:FilterLogEvents"
      Resource = each.value
    }]
  })
}

resource "aws_iam_role_policy_attachment" "reader" {
  for_each   = aws_iam_policy.reader
  role       = aws_iam_role.reader.name
  policy_arn = each.value.arn
}
