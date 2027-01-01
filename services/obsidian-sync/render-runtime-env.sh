#!/usr/bin/env bash
# Fetch COUCHDB_PASSWORD from OCI Vault via VM Instance Principal and write
# runtime environment to RAM-backed /run/obsidian-sync/couchdb.env (tmpfs, 0600).
set -euo pipefail

CONFIG_FILE="/opt/apps/obsidian-sync/config.env"
RUNTIME_DIR="/run/obsidian-sync"
RUNTIME_ENV="${RUNTIME_DIR}/couchdb.env"

if [ ! -f "${CONFIG_FILE}" ]; then
  echo "ERROR: Missing ${CONFIG_FILE}." >&2
  exit 1
fi

set -a
# shellcheck disable=SC1090
source "${CONFIG_FILE}"
set +a

: "${OCI_VAULT_ID:?OCI_VAULT_ID must be set in ${CONFIG_FILE}}"
: "${COUCHDB_SECRET_NAME:?COUCHDB_SECRET_NAME must be set in ${CONFIG_FILE}}"
COUCHDB_USER="${COUCHDB_USER:-obsidian_admin}"
COUCHDB_DATABASE="${COUCHDB_DATABASE:-obsidian}"

# Verify /run/obsidian-sync is backed by tmpfs
install -d -m 0700 -o root -g root "${RUNTIME_DIR}"
FSTYPE="$(df -T "${RUNTIME_DIR}" | awk 'NR==2 {print $2}')"
if [ "${FSTYPE}" != "tmpfs" ]; then
  echo "ERROR: ${RUNTIME_DIR} is on '${FSTYPE}', expected tmpfs!" >&2
  exit 1
fi

COUCHDB_PASSWORD="$(/usr/local/bin/oci-fetch-secret --vault-id "${OCI_VAULT_ID}" --secret-name "${COUCHDB_SECRET_NAME}")"
if [ -z "${COUCHDB_PASSWORD}" ]; then
  echo "ERROR: Empty secret returned for '${COUCHDB_SECRET_NAME}'." >&2
  exit 1
fi

TMP_ENV="$(mktemp "${RUNTIME_DIR}/.couchdb.env.XXXXXX")"
chmod 0600 "${TMP_ENV}"
{
  printf 'COUCHDB_USER=%s\n' "${COUCHDB_USER}"
  printf 'COUCHDB_PASSWORD=%s\n' "${COUCHDB_PASSWORD}"
  printf 'COUCHDB_DATABASE=%s\n' "${COUCHDB_DATABASE}"
} > "${TMP_ENV}"
mv -f "${TMP_ENV}" "${RUNTIME_ENV}"
chmod 0600 "${RUNTIME_ENV}"
unset COUCHDB_PASSWORD
