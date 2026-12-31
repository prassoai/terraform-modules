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

variable "project_id" {
  type        = string
  description = "Project ID hosting the identity pool, service account and Cloud Logging quota."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id must be a Google Cloud project ID."
  }
}

variable "log_view" {
  type        = string
  description = "Full resource name of one existing Cloud Logging view. The view can be in a different project."

  validation {
    condition     = can(regex("^projects/[a-z0-9-]+/locations/[a-z0-9-]+/buckets/[A-Za-z0-9_.-]+/views/[A-Za-z0-9_.-]+$", var.log_view))
    error_message = "log_view must be projects/PROJECT/locations/LOCATION/buckets/BUCKET/views/VIEW with no wildcards."
  }
}
