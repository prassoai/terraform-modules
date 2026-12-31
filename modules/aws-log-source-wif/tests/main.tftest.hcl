mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_data "aws_region" {
    defaults = { id = "us-east-1" }
  }
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = { arn = "arn:aws:iam::123456789012:oidc-provider/oidc.murmur.dev/agents/github_app/12345" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/team/logs/payments-audit-logs" }
  }
  mock_resource "aws_iam_policy" {
    defaults = { arn = "arn:aws:iam::123456789012:policy/payments-audit-logs-filter-1" }
  }
}

variables {
  tenant_id       = "github_app/12345"
  name            = "payments-audit"
  workspaces      = ["payments", "payments-review"]
  service_profile = "watchdog"
  log_group_names = ["/apps/payments", "/apps/payments-jobs"]
  role_path       = "/team/logs/"
}

run "reader_trust_and_catalog_match" {
  command = apply

  assert {
    condition = jsondecode(aws_iam_role.reader.assume_role_policy).Statement[0] == jsondecode(jsonencode({
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = aws_iam_openid_connect_provider.reader[0].arn }
      Condition = { StringEquals = {
        "oidc.murmur.dev/agents/github_app/12345:aud" = yamldecode(output.oidc_config_yaml).audience
        "oidc.murmur.dev/agents/github_app/12345:sub" = "service_profile/github_app/12345/watchdog"
      } }
    }))
    error_message = "The role must trust exactly this issuer, audience and service-profile subject."
  }

  assert {
    condition     = aws_iam_openid_connect_provider.reader[0].url == "https://oidc.murmur.dev/agents/github_app/12345" && one(aws_iam_openid_connect_provider.reader[0].client_id_list) == output.oidc_audience
    error_message = "The account provider must register the tenant issuer and role-specific audience."
  }

  assert {
    condition = jsondecode(aws_iam_policy.reader["1"].policy).Statement == jsondecode(jsonencode([{
      Effect   = "Allow"
      Action   = "logs:FilterLogEvents"
      Resource = ["arn:aws:logs:us-east-1:123456789012:log-group:/apps/payments:*", "arn:aws:logs:us-east-1:123456789012:log-group:/apps/payments-jobs:*"]
    }]))
    error_message = "CloudWatch access must be confined to filtering the exact requested log group."
  }

  assert {
    condition = (
      yamldecode(output.oidc_config_yaml).subject == "OIDC_SUBJECT_OWNER" &&
      yamldecode(output.oidc_config_yaml).audience == aws_iam_role.reader.arn &&
      yamldecode(output.log_connection_yaml).cloudwatch.roleArn == aws_iam_role.reader.arn &&
      yamldecode(output.log_connection_yaml).cloudwatch.region == "us-east-1" &&
      yamldecode(output.log_connection_yaml).cloudwatch.oidcConfig == yamldecode(output.oidc_config_yaml).name &&
      yamldecode(output.log_source_yaml).connection == yamldecode(output.log_connection_yaml).name &&
      toset(yamldecode(output.log_source_yaml).cloudwatch.logGroups) == var.log_group_names &&
      toset(yamldecode(output.oidc_config_yaml).workspaceUse.workspaces) == var.workspaces &&
      yamldecode(output.log_source_yaml).workspaceUse.scope == "WORKSPACE_USE_SCOPE_SELECTED" &&
      yamldecode(output.oidc_config_yaml).workspaceUse.scope == "WORKSPACE_USE_SCOPE_SELECTED" &&
      toset(yamldecode(output.log_source_yaml).workspaceUse.workspaces) == var.workspaces &&
      one(one(yamldecode(output.oidc_config_yaml).grants).users) == "service-profile:watchdog" &&
      one(one(yamldecode(output.log_source_yaml).grants).inline.permissions) == "log-source.use"
    )
    error_message = "The catalog documents must connect the same identity, workspace and group authorized on AWS."
  }
}

run "shared_issuer_provider" {
  command = plan
  variables {
    create_oidc_provider = false
    issuer_base_url      = "https://oidc.example.com"
    role_path            = "/"
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.reader) == 0 && jsondecode(aws_iam_role.reader.assume_role_policy).Statement[0].Principal.Federated == "arn:aws:iam::123456789012:oidc-provider/oidc.example.com/agents/github_app/12345"
    error_message = "An existing issuer registration is reused without managing it twice."
  }

  assert {
    condition     = output.oidc_audience == "arn:aws:iam::123456789012:role/payments-audit-logs"
    error_message = "The default IAM role path must produce the unqualified role ARN as its audience."
  }
}

run "reject_wildcard_group" {
  command = plan
  variables {
    log_group_names = ["/apps/*"]
  }
  expect_failures = [var.log_group_names]
}

run "role_path_boundary_and_tags" {
  command = apply
  variables {
    permissions_boundary_arn = "arn:aws:iam::123456789012:policy/reader-boundary"
    tags                     = { Team = "payments" }
  }

  assert {
    condition = (
      aws_iam_role.reader.path == "/team/logs/" &&
      aws_iam_role.reader.permissions_boundary == "arn:aws:iam::123456789012:policy/reader-boundary" &&
      aws_iam_role.reader.tags["Team"] == "payments" &&
      aws_iam_policy.reader["1"].tags["Team"] == "payments" &&
      aws_iam_openid_connect_provider.reader[0].tags["Team"] == "payments" &&
      output.oidc_audience == output.role_arn &&
      one(aws_iam_openid_connect_provider.reader[0].client_id_list) == output.role_arn &&
      jsondecode(aws_iam_role.reader.assume_role_policy).Statement[0].Condition.StringEquals["oidc.murmur.dev/agents/github_app/12345:aud"] == output.role_arn &&
      yamldecode(output.oidc_config_yaml).audience == output.role_arn
    )
    error_message = "The path must be reflected in the audience and trust, and the role must carry the configured boundary and tags."
  }
}

run "fifty_long_group_names_fit_aws_policy_limits" {
  command = plan
  variables {
    log_group_names = [for n in range(50) : format("group-%0506d", n)]
  }

  assert {
    condition = (
      length(aws_iam_role_policy_attachment.reader) <= 10 &&
      alltrue([for policy in aws_iam_policy.reader : length(policy.policy) <= 6144]) &&
      toset(flatten([for policy in aws_iam_policy.reader : jsondecode(policy.policy).Statement[0].Resource])) ==
      toset([for name in var.log_group_names : "arn:aws:logs:us-east-1:123456789012:log-group:${name}:*"])
    )
    error_message = "All 50 maximum-length group names must be covered by policies within IAM size and attachment limits."
  }
}

run "reject_too_many_groups" {
  command = plan
  variables {
    log_group_names = [for n in range(51) : "group-${n}"]
  }
  expect_failures = [var.log_group_names]
}

run "reject_role_path_that_exceeds_audience_limit" {
  command = plan
  variables {
    create_oidc_provider = false
    role_path            = "/${replace(format("%0250d", 0), "0", "a")}/"
  }
  expect_failures = [aws_iam_role.reader]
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
