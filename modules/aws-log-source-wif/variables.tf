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
    condition     = can(regex("^[a-z][a-z0-9-]{0,47}[a-z0-9]$", var.name)) && var.name != "murmur" && !startswith(var.name, "murmur-")
    error_message = "name must be 2 to 49 lowercase letters, digits or hyphens, begin with a letter, end with a letter or digit, and avoid the murmur- prefix."
  }
}

variable "workspace" {
  type        = string
  description = "Existing Murmur workspace whose agent may use this source."

  validation {
    condition     = length(trimspace(var.workspace)) > 0
    error_message = "workspace must identify one existing Murmur workspace."
  }
}

variable "service_profile" {
  type        = string
  description = "Existing Murmur service profile that owns the agent or is borrowed for its OIDC identity."

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.service_profile))
    error_message = "service_profile must be a single service profile name."
  }
}

variable "log_group_name" {
  type        = string
  description = "Exact existing CloudWatch Logs group name in the AWS provider's account and region."

  validation {
    condition     = can(regex("^[A-Za-z0-9_./#-]{1,512}$", var.log_group_name))
    error_message = "log_group_name must be an exact CloudWatch Logs group name without wildcards."
  }
}

variable "create_oidc_provider" {
  type        = bool
  default     = true
  description = "Create the account's IAM OIDC provider for this tenant issuer. Set false to use an existing provider configured with this module's audience."
}
