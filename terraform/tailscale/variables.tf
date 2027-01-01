variable "tailnet" {
  description = "Tailnet name (use \"-\" for the default tailnet associated with your credentials)."
  type        = string
  default     = "-"
}

variable "api_key" {
  description = "Optional Tailscale API key override. Prefer setting TAILSCALE_API_KEY in .env."
  type        = string
  sensitive   = true
  default     = null
}

variable "oauth_client_id" {
  description = "Optional Tailscale OAuth client ID override. Prefer setting TAILSCALE_OAUTH_CLIENT_ID in .env."
  type        = string
  sensitive   = true
  default     = null
}

variable "oauth_client_secret" {
  description = "Optional Tailscale OAuth client secret override. Prefer setting TAILSCALE_OAUTH_CLIENT_SECRET in .env."
  type        = string
  sensitive   = true
  default     = null
}

variable "enable_magic_dns" {
  description = "Enable MagicDNS for the tailnet (required for HTTPS *.ts.net certificates)."
  type        = bool
  default     = true
}

variable "manage_acl" {
  description = "Manage the entire tailnet policy file from policy.hujson. Leave false until you inspect your existing ACL with `make tailscale-acl-show` and merge any existing rules."
  type        = bool
  default     = false
}

variable "use_device_tag" {
  description = "Tag the generated VM auth key with device_tag. Defaults to true because OAuth clients with auth_keys scope must attach their authorized tag to every generated key."
  type        = bool
  default     = true
}

variable "device_tag" {
  description = "Tailscale ACL tag applied to the OCI VM auth key."
  type        = string
  default     = "tag:personal-prod"

  validation {
    condition     = startswith(var.device_tag, "tag:")
    error_message = "device_tag must start with 'tag:'."
  }
}

variable "auth_key_expiry_seconds" {
  description = "Lifetime of the generated node auth key in seconds (max 7776000 = 90 days)."
  type        = number
  default     = 7776000

  validation {
    condition     = var.auth_key_expiry_seconds >= 60 && var.auth_key_expiry_seconds <= 7776000
    error_message = "auth_key_expiry_seconds must be between 60 and 7776000 (90 days)."
  }
}

variable "auth_key_reusable" {
  description = "Whether the generated auth key can be reused across multiple VM rebuilds."
  type        = bool
  default     = false
}
