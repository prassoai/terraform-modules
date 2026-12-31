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
    defaults = { arn = "arn:aws:iam::123456789012:role/payments-audit-logs" }
  }
}

variables {
  tenant_id       = "github_app/12345"
  name            = "payments-audit"
  workspace       = "payments"
  service_profile = "watchdog"
  log_group_name  = "/apps/payments"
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
    condition = jsondecode(aws_iam_role_policy.reader.policy).Statement == jsondecode(jsonencode([{
      Effect   = "Allow"
      Action   = "logs:FilterLogEvents"
      Resource = "arn:aws:logs:us-east-1:123456789012:log-group:/apps/payments:*"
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
      one(yamldecode(output.log_source_yaml).cloudwatch.logGroups) == "/apps/payments" &&
      yamldecode(output.log_source_yaml).workspaceUse.scope == "WORKSPACE_USE_SCOPE_SELECTED" &&
      yamldecode(output.oidc_config_yaml).workspaceUse.scope == "WORKSPACE_USE_SCOPE_SELECTED" &&
      one(yamldecode(output.log_source_yaml).workspaceUse.workspaces) == "payments" &&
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
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.reader) == 0 && jsondecode(aws_iam_role.reader.assume_role_policy).Statement[0].Principal.Federated == "arn:aws:iam::123456789012:oidc-provider/oidc.example.com/agents/github_app/12345"
    error_message = "An existing issuer registration is reused without managing it twice."
  }
}

run "reject_wildcard_group" {
  command = plan
  variables {
    log_group_name = "/apps/*"
  }
  expect_failures = [var.log_group_name]
}
