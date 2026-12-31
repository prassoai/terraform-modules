variable "tenant_id" {
  type        = string
  description = "Murmur tenant identity in github_app/NUMERIC_ID form."

  validation {
    condition     = can(regex("^github_app/[1-9][0-9]*$", var.tenant_id))
    error_message = "tenant_id must be github_app/ followed by the numeric GitHub organization ID."
  }
}

variable "issuer_base_url" {
  type        = string
  default     = "https://oidc.murmur.dev"
  description = "HTTPS origin of the Murmur OIDC issuer. The module appends /agents/TENANT_ID."

  validation {
    condition     = can(regex("^https://[a-zA-Z0-9.-]+$", var.issuer_base_url))
    error_message = "issuer_base_url must be an HTTPS origin without a path or trailing slash."
  }
}

variable "name" {
  type        = string
  description = "Unique name for this reader and its Murmur OIDC config, connection and source."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,58}$", var.name)) && var.name != "murmur" && !startswith(var.name, "murmur-")
    error_message = "name must start with a lowercase letter, contain at most 59 lowercase letters, digits or hyphens, and avoid the reserved name murmur and the murmur- prefix."
  }
}

variable "workspaces" {
  type        = set(string)
  description = "Explicit set of existing Murmur workspaces that may use the reader."

  validation {
    condition     = length(var.workspaces) > 0 && alltrue([for name in var.workspaces : can(regex("^[a-z][a-z0-9-]{0,62}$", name))])
    error_message = "Provide at least one workspace name. Each must start with a lowercase letter and contain at most 63 lowercase letters, digits or hyphens."
  }
}

variable "service_profile" {
  type        = string
  description = "Existing Murmur service profile that owns the agent or is borrowed for its OIDC identity."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,62}$", var.service_profile))
    error_message = "service_profile must start with a lowercase letter and contain at most 63 lowercase letters, digits or hyphens."
  }
}

variable "log_group_names" {
  type        = set(string)
  description = "Exact existing CloudWatch Logs group names in the AWS provider's account and region."

  validation {
    condition     = length(var.log_group_names) >= 1 && length(var.log_group_names) <= 50 && alltrue([for name in var.log_group_names : can(regex("^[A-Za-z0-9_./#-]{1,512}$", name))])
    error_message = "Provide 1 to 50 exact CloudWatch Logs group names without wildcards."
  }
}

variable "create_oidc_provider" {
  type        = bool
  default     = true
  description = "Create the account's IAM OIDC provider for this tenant issuer. Set false to use an existing provider configured with this module's audience."
}

variable "permissions_boundary_arn" {
  type        = string
  default     = null
  description = "Optional IAM managed policy ARN to use as the reader role's permissions boundary."
}

variable "role_path" {
  type        = string
  default     = "/"
  description = "IAM path for the role. The path is part of the role ARN and OIDC audience."

  validation {
    condition     = length(var.role_path) <= 512 && can(regex("^/([A-Za-z0-9+=,.@_/-]+/)?$", var.role_path))
    error_message = "role_path must be / or a path of at most 512 characters with leading and trailing slashes and only letters, digits, /, +, =, comma, period, @, underscore or hyphen."
  }
}

variable "tags" {
  type        = map(string)
  default     = {}
  description = "Tags for the IAM resources created by this module."
}
