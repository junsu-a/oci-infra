terraform {
  required_version = ">= 1.17.0"

  required_providers {
    tailscale = {
      source  = "tailscale/tailscale"
      version = "~> 0.30.0"
    }
  }
}

# Credentials can be supplied via environment variables (recommended, loaded from .env):
#   TAILSCALE_API_KEY
# OR:
#   TAILSCALE_OAUTH_CLIENT_ID + TAILSCALE_OAUTH_CLIENT_SECRET
provider "tailscale" {
  tailnet             = var.tailnet
  api_key             = var.api_key
  oauth_client_id     = var.oauth_client_id
  oauth_client_secret = var.oauth_client_secret
}
