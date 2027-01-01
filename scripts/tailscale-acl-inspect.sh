#!/usr/bin/env bash
# Fetch and display the current Tailscale tailnet ACL (HuJSON) without modifying it.
# Supports either TAILSCALE_API_KEY or TAILSCALE_OAUTH_CLIENT_ID + TAILSCALE_OAUTH_CLIENT_SECRET.
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "${REPO_ROOT}/scripts/lib-secrets.sh"
load_tailscale_secrets

TAILNET="${TAILSCALE_TAILNET:--}"
TOKEN=""

if [ -n "${TAILSCALE_OAUTH_CLIENT_ID:-}" ] && [ -n "${TAILSCALE_OAUTH_CLIENT_SECRET:-}" ]; then
  echo "==> Exchanging OAuth client credentials for short-lived API token..." >&2
  TOKEN="$(curl -fsS -X POST "https://api.tailscale.com/api/v2/oauth/token" \
    -d "client_id=${TAILSCALE_OAUTH_CLIENT_ID}" \
    -d "client_secret=${TAILSCALE_OAUTH_CLIENT_SECRET}" \
    | jq -er '.access_token')"
elif [ -n "${TAILSCALE_API_KEY:-}" ]; then
  TOKEN="${TAILSCALE_API_KEY}"
else
  echo "ERROR: Store Tailscale OAuth credentials in OCI Vault via 'make secrets-set' first." >&2
  exit 1
fi

echo "==> Current tailnet policy file (tailnet: ${TAILNET}):" >&2
curl -fsS \
  -H "Authorization: Bearer ${TOKEN}" \
  -H "Accept: application/hujson" \
  "https://api.tailscale.com/api/v2/tailnet/${TAILNET}/acl"
echo ""
echo "==> Next step: merge any existing rules you want to keep into terraform/tailscale/policy.hujson" >&2
echo "    before setting manage_acl = true in terraform/tailscale/terraform.tfvars." >&2
