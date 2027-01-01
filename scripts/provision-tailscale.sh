#!/usr/bin/env bash
# Idempotent Tailscale install + Tailscale Serve setup for Ubuntu 24.04 ARM64.
# Runs ON the VM (or piped via SSH from scripts/deploy-obsidian-sync.sh).
#
# Optional env vars:
#   TAILSCALE_AUTH_KEY   Preauthorized auth key to join the tailnet non-interactively
#   TAILSCALE_HOSTNAME   MagicDNS hostname (default: obsidian-sync)
#   COUCHDB_PORT         Local loopback port to proxy (default: 5984)
set -euo pipefail

TAILSCALE_HOSTNAME="${TAILSCALE_HOSTNAME:-obsidian-sync}"
COUCHDB_PORT="${COUCHDB_PORT:-5984}"

# 1. Install Tailscale from official Ubuntu apt repository (idempotent)
if ! command -v tailscale >/dev/null 2>&1; then
  echo "==> Installing Tailscale for Ubuntu $(. /etc/os-release && echo "${VERSION_CODENAME}")..."
  CODENAME="$(. /etc/os-release && echo "${VERSION_CODENAME}")"
  sudo mkdir -p -m 755 /usr/share/keyrings
  curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/${CODENAME}.noarmor.gpg" \
    | sudo tee /usr/share/keyrings/tailscale-archive-keyring.gpg >/dev/null
  curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/${CODENAME}.tailscale-keyring.list" \
    | sudo tee /etc/apt/sources.list.d/tailscale.list >/dev/null
  sudo apt-get update -y
  sudo apt-get install -y tailscale
fi

sudo systemctl enable --now tailscaled

# 2. Check current Tailscale backend state
BACKEND_STATE="$(tailscale status --json 2>/dev/null | jq -r '.BackendState // "Unknown"' || echo "Unknown")"
echo "==> tailscaled state: ${BACKEND_STATE}"

if [ "${BACKEND_STATE}" != "Running" ]; then
  if [ -n "${TAILSCALE_AUTH_KEY:-}" ]; then
    echo "==> Joining tailnet as hostname '${TAILSCALE_HOSTNAME}'..."
    sudo tailscale up \
      --auth-key="${TAILSCALE_AUTH_KEY}" \
      --hostname="${TAILSCALE_HOSTNAME}"
    BACKEND_STATE="$(tailscale status --json | jq -r '.BackendState // "Unknown"')"
  else
    echo "==> Tailscale is installed and active, but not yet joined to a tailnet."
    echo "    Next step: complete docs/manual-setup.md, then run 'make tailscale-apply && make deploy'"
    echo "    (or authenticate interactively with: sudo tailscale up --hostname=${TAILSCALE_HOSTNAME})"
    exit 0
  fi
fi

# 3. Configure persistent Tailscale Serve HTTPS proxy -> http://127.0.0.1:${COUCHDB_PORT}
if [ "${BACKEND_STATE}" = "Running" ]; then
  echo "==> Configuring Tailscale Serve (HTTPS :443 -> http://127.0.0.1:${COUCHDB_PORT})..."
  sudo tailscale serve --bg "${COUCHDB_PORT}"
  echo "==> Tailscale Serve status:"
  tailscale serve status
  DNS_NAME="$(tailscale status --json | jq -r '.Self.DNSName // ""' | sed 's/\.$//')"
  if [ -n "${DNS_NAME}" ]; then
    echo "==> Tailnet HTTPS endpoint: https://${DNS_NAME}"
  fi
fi
