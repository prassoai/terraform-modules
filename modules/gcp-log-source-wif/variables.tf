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
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.name)) && var.name != "murmur" && !startswith(var.name, "murmur-") && !startswith(var.name, "gcp-")
    error_message = "name must be 6 to 30 lowercase letters, digits or hyphens, begin with a letter, end with a letter or digit, and avoid the murmur- and gcp- prefixes."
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

variable "project_id" {
  type        = string
  description = "Project ID hosting the identity pool, service account and Cloud Logging quota."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id must be a Google Cloud project ID."
  }
}

variable "log_views" {
  type        = set(string)
  description = "Full resource names of existing Cloud Logging views, which may be in different projects."

  validation {
    condition     = length(var.log_views) >= 1 && length(var.log_views) <= 50 && alltrue([for name in var.log_views : can(regex("^projects/[a-z0-9-]+/locations/[a-z0-9-]+/buckets/[A-Za-z0-9_.-]+/views/[A-Za-z0-9_.-]+$", name))])
    error_message = "Provide 1 to 50 exact log view names in projects/PROJECT/locations/LOCATION/buckets/BUCKET/views/VIEW form."
  }
}

variable "enable_apis" {
  type        = bool
  default     = true
  description = "Manage API enablement in the federation project. Set false if IAM, IAM Credentials, STS and Logging APIs are enabled outside this module."
}
