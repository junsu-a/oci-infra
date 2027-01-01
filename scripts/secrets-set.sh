#!/usr/bin/env bash
# Interactively store or rotate project secrets in Always Free OCI Vault.
# Values are never echoed, logged, written to .env, or passed on command lines.
#
# Flags:
#   --init-couchdb-password   Non-interactively generate obsidian-couchdb-password if missing
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "${REPO_ROOT}/scripts/lib-secrets.sh"

INIT_COUCHDB_ONLY=0
for arg in "$@"; do
  case "${arg}" in
    --init-couchdb-password) INIT_COUCHDB_ONLY=1 ;;
    -h|--help)
      sed -n '2,6p' "$0"
      exit 0
      ;;
    *)
      echo "ERROR: Unknown argument '${arg}'." >&2
      exit 2
      ;;
  esac
done

_resolve_oci_vault_context
: "${OCI_VAULT_ID:?OCI_VAULT_ID is not set — run 'make oci-apply' first}"
: "${OCI_VAULT_KEY_ID:?OCI_VAULT_KEY_ID is not set — run 'make oci-apply' first}"

echo "==> Target OCI Vault: ${OCI_VAULT_ID}"

if [ "${INIT_COUCHDB_ONLY}" -eq 1 ]; then
  if [ -n "$(oci_secret_id_by_name "${COUCHDB_SECRET_NAME}")" ]; then
    echo "    Secret '${COUCHDB_SECRET_NAME}' already exists (ACTIVE); leaving unchanged."
    exit 0
  fi
  NEW_PW="$(openssl rand -hex 24)"
  oci_secret_put "${COUCHDB_SECRET_NAME}" "${NEW_PW}" "CouchDB admin password for self-hosted Obsidian LiveSync"
  unset NEW_PW
  exit 0
fi

# 1. Tailscale OAuth Client ID
echo ""
TS_ID_EXISTS="$(oci_secret_id_by_name "tailscale-oauth-client-id")"
if [ -n "${TS_ID_EXISTS}" ]; then
  printf "Tailscale OAuth Client ID [Enter to keep existing]: "
else
  printf "Tailscale OAuth Client ID (press Enter to skip): "
fi
read -r TS_ID_INPUT
if [ -n "${TS_ID_INPUT}" ]; then
  oci_secret_put "tailscale-oauth-client-id" "${TS_ID_INPUT}" "Tailscale OAuth client ID for Terraform"
  unset TS_ID_INPUT
fi

# 2. Tailscale OAuth Client Secret (hidden input)
TS_SECRET_EXISTS="$(oci_secret_id_by_name "tailscale-oauth-client-secret")"
if [ -n "${TS_SECRET_EXISTS}" ]; then
  printf "Tailscale OAuth Client Secret (hidden) [Enter to keep existing]: "
else
  printf "Tailscale OAuth Client Secret (hidden, press Enter to skip): "
fi
read -rsp "" TS_SECRET_INPUT
echo ""
if [ -n "${TS_SECRET_INPUT}" ]; then
  oci_secret_put "tailscale-oauth-client-secret" "${TS_SECRET_INPUT}" "Tailscale OAuth client secret for Terraform"
  unset TS_SECRET_INPUT
fi

# 3. CouchDB admin password
echo ""
COUCH_EXISTS="$(oci_secret_id_by_name "${COUCHDB_SECRET_NAME}")"
if [ -n "${COUCH_EXISTS}" ]; then
  printf "Rotate '%s'? [y/N]: " "${COUCHDB_SECRET_NAME}"
  read -r ROTATE_ANS
  if [[ "${ROTATE_ANS}" =~ ^[Yy]$ ]]; then
    printf "New password (hidden) [Enter to auto-generate]: "
    read -rsp "" NEW_PW
    echo ""
    if [ -z "${NEW_PW}" ]; then
      NEW_PW="$(openssl rand -hex 24)"
    fi
    oci_secret_put "${COUCHDB_SECRET_NAME}" "${NEW_PW}" "CouchDB admin password for self-hosted Obsidian LiveSync"
    unset NEW_PW
    echo "    Note: run 'make deploy' so CouchDB reloads the rotated password."
  fi
else
  printf "CouchDB password not found. Auto-generate strong password? [Y/n]: "
  read -r GEN_ANS
  if [[ "${GEN_ANS}" =~ ^[Nn]$ ]]; then
    printf "Enter CouchDB password (hidden): "
    read -rsp "" NEW_PW
    echo ""
  else
    NEW_PW="$(openssl rand -hex 24)"
  fi
  if [ -n "${NEW_PW}" ]; then
    oci_secret_put "${COUCHDB_SECRET_NAME}" "${NEW_PW}" "CouchDB admin password for self-hosted Obsidian LiveSync"
    unset NEW_PW
  fi
fi

echo ""
echo "==> Done. Run 'make secrets-status' to verify stored secrets."
