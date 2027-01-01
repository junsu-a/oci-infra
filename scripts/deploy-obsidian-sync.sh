#!/usr/bin/env bash
# Deploy or upgrade Obsidian LiveSync (CouchDB 3.5 + Tailscale Serve) on the OCI VM.
# Uses OCI Vault + VM Instance Principal (RAM-backed /run/obsidian-sync/couchdb.env)
# so no plaintext CouchDB password is stored on disk on either MacBook or VM.
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "${REPO_ROOT}/scripts/lib-secrets.sh"
_resolve_oci_vault_context

SSH_HOST="${SSH_HOST:-oci-arm}"
REMOTE_DIR="/opt/apps/obsidian-sync"
COUCHDB_USER="${COUCHDB_USER:-obsidian_admin}"
COUCHDB_DATABASE="${COUCHDB_DATABASE:-obsidian}"
COUCHDB_SECRET_NAME="${COUCHDB_SECRET_NAME:-obsidian-couchdb-password}"
TAILSCALE_HOSTNAME="${TAILSCALE_HOSTNAME:-obsidian-sync}"

: "${OCI_VAULT_ID:?OCI_VAULT_ID is not set — run 'make oci-apply' first}"

# Verify the CouchDB secret exists in OCI Vault before deploying
if [ -z "$(oci_secret_id_by_name "${COUCHDB_SECRET_NAME}")" ]; then
  echo "ERROR: Secret '${COUCHDB_SECRET_NAME}' not found in OCI Vault. Run 'make secrets-set' first." >&2
  exit 1
fi

# Optionally pull Tailscale auth key from terraform/tailscale output
AUTH_KEY="${TAILSCALE_AUTH_KEY:-}"
if [ -z "${AUTH_KEY}" ] && [ -d "${REPO_ROOT}/terraform/tailscale/.terraform" ]; then
  AUTH_KEY="$(terraform -chdir="${REPO_ROOT}/terraform/tailscale" output -raw tailnet_auth_key 2>/dev/null || true)"
fi

echo "==> Preparing ${REMOTE_DIR} and /opt/oci-sdk on ${SSH_HOST}..."
ssh "${SSH_HOST}" "set -euo pipefail
  mkdir -p '${REMOTE_DIR}/data' '${REMOTE_DIR}/etc/local.d' && chmod 755 '${REMOTE_DIR}'
  if [ ! -x /opt/oci-sdk/bin/python3 ] || ! /opt/oci-sdk/bin/python3 -c 'import oci' >/dev/null 2>&1; then
    echo '    Installing OCI Python SDK into /opt/oci-sdk (one-time)...'
    sudo apt-get update -y >/dev/null
    sudo apt-get install -y python3-venv >/dev/null
    sudo python3 -m venv /opt/oci-sdk
    sudo /opt/oci-sdk/bin/pip install --no-cache-dir --quiet oci
  fi
"

echo "==> Uploading service files (preserving data/ and etc/local.d/docker.ini)..."
ssh "${SSH_HOST}" "sudo tee '${REMOTE_DIR}/docker-compose.yml' >/dev/null && sudo chown ubuntu:ubuntu '${REMOTE_DIR}/docker-compose.yml'" < "${REPO_ROOT}/services/obsidian-sync/docker-compose.yml"
ssh "${SSH_HOST}" "sudo tee '${REMOTE_DIR}/init-couchdb.sh' >/dev/null && sudo chown ubuntu:ubuntu '${REMOTE_DIR}/init-couchdb.sh' && chmod +x '${REMOTE_DIR}/init-couchdb.sh'" < "${REPO_ROOT}/services/obsidian-sync/init-couchdb.sh"
ssh "${SSH_HOST}" "sudo tee '${REMOTE_DIR}/etc/local.d/livesync.ini' >/dev/null && sudo chown 5984:5984 '${REMOTE_DIR}/etc/local.d/livesync.ini' && sudo chmod 644 '${REMOTE_DIR}/etc/local.d/livesync.ini'" < "${REPO_ROOT}/services/obsidian-sync/etc/local.d/livesync.ini"
ssh "${SSH_HOST}" "sudo tee /usr/local/bin/oci-fetch-secret >/dev/null && sudo chmod 755 /usr/local/bin/oci-fetch-secret" < "${REPO_ROOT}/services/obsidian-sync/oci-fetch-secret.py"
ssh "${SSH_HOST}" "sudo tee '${REMOTE_DIR}/render-runtime-env.sh' >/dev/null && sudo chown root:root '${REMOTE_DIR}/render-runtime-env.sh' && sudo chmod 755 '${REMOTE_DIR}/render-runtime-env.sh'" < "${REPO_ROOT}/services/obsidian-sync/render-runtime-env.sh"
ssh "${SSH_HOST}" "sudo tee /etc/systemd/system/obsidian-sync.service >/dev/null && sudo chmod 644 /etc/systemd/system/obsidian-sync.service" < "${REPO_ROOT}/services/obsidian-sync/obsidian-sync.service"

echo "==> Writing non-secret config.env and removing any legacy disk .env..."
{
  printf 'OCI_VAULT_ID=%s\n' "${OCI_VAULT_ID}"
  printf 'COUCHDB_SECRET_NAME=%s\n' "${COUCHDB_SECRET_NAME}"
  printf 'COUCHDB_USER=%s\n' "${COUCHDB_USER}"
  printf 'COUCHDB_DATABASE=%s\n' "${COUCHDB_DATABASE}"
} | ssh "${SSH_HOST}" "umask 022 && sudo tee '${REMOTE_DIR}/config.env' >/dev/null && sudo rm -f '${REMOTE_DIR}/.env'"

echo "==> Fetching CouchDB secret via Instance Principal into RAM-backed /run/obsidian-sync/couchdb.env..."
ssh "${SSH_HOST}" "set -euo pipefail
  sudo systemctl daemon-reload
  sudo systemctl enable obsidian-sync.service >/dev/null
  sudo '${REMOTE_DIR}/render-runtime-env.sh'
  # If the Vault password was rotated since docker.ini was written, remove docker.ini
  # so CouchDB's entrypoint re-hashes the new password from /run/obsidian-sync/couchdb.env.
  if [ -f '${REMOTE_DIR}/etc/local.d/docker.ini' ]; then
    STATUS=\"\$(sudo bash -c 'set -a && . /run/obsidian-sync/couchdb.env && set +a && curl -s -o /dev/null -w \"%{http_code}\" -u \"\${COUCHDB_USER}:\${COUCHDB_PASSWORD}\" http://127.0.0.1:5984/_up' || echo '000')\"
    if [ \"\${STATUS}\" = '401' ] || [ \"\${STATUS}\" = '403' ]; then
      echo '    Detected rotated CouchDB password; regenerating etc/local.d/docker.ini...'
      sudo rm -f '${REMOTE_DIR}/etc/local.d/docker.ini'
    fi
  fi
  sudo systemctl start obsidian-sync.service
  cd '${REMOTE_DIR}' && sudo docker compose up -d --force-recreate --remove-orphans
"

echo "==> Initializing CouchDB single-node cluster, LiveSync config, and database '${COUCHDB_DATABASE}'..."
ssh "${SSH_HOST}" "sudo '${REMOTE_DIR}/init-couchdb.sh'"

echo "==> Provisioning Tailscale and Tailscale Serve on ${SSH_HOST}..."
{
  printf 'export TAILSCALE_HOSTNAME=%q\n' "${TAILSCALE_HOSTNAME}"
  printf 'export TAILSCALE_AUTH_KEY=%q\n' "${AUTH_KEY}"
  cat "${REPO_ROOT}/scripts/provision-tailscale.sh"
} | ssh "${SSH_HOST}" 'bash -s'

echo "==> Deploy finished. Run 'make verify' to check Instance Principal tmpfs env, binding, auth, CORS, public isolation, and tailnet HTTPS."
