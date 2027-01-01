#!/usr/bin/env bash
# Restore CouchDB 3.5 data on the OCI VM and/or plain Markdown files from a backup directory.
#
# Usage:
#   ./scripts/restore.sh --backup-dir <dir> [--target-vault <dest_dir>]
#                        [--couchdb-only | --vault-only] [--force-overwrite] --yes
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "${REPO_ROOT}/scripts/lib-secrets.sh"
_resolve_oci_vault_context

SSH_HOST="${SSH_HOST:-oci-arm}"
REMOTE_DIR="/opt/apps/obsidian-sync"
COUCHDB_USER="${COUCHDB_USER:-obsidian_admin}"
COUCHDB_DATABASE="${COUCHDB_DATABASE:-obsidian}"

BACKUP_DIR_ARG=""
TARGET_VAULT=""
RESTORE_COUCHDB=1
RESTORE_VAULT=1
FORCE_OVERWRITE=0
CONFIRMED=0

while [ $# -gt 0 ]; do
  case "$1" in
    --backup-dir)
      BACKUP_DIR_ARG="$2"
      shift 2
      ;;
    --target-vault)
      TARGET_VAULT="$2"
      shift 2
      ;;
    --couchdb-only)
      RESTORE_VAULT=0
      shift
      ;;
    --vault-only)
      RESTORE_COUCHDB=0
      shift
      ;;
    --force-overwrite)
      FORCE_OVERWRITE=1
      shift
      ;;
    --yes)
      CONFIRMED=1
      shift
      ;;
    -h|--help)
      sed -n '2,6p' "$0"
      exit 0
      ;;
    *)
      echo "ERROR: Unknown argument '$1'." >&2
      exit 2
      ;;
  esac
done

if [ -z "${BACKUP_DIR_ARG}" ] || [ ! -d "${BACKUP_DIR_ARG}" ]; then
  echo "ERROR: --backup-dir must point to an existing backup directory." >&2
  exit 1
fi

if [ "${CONFIRMED}" -ne 1 ]; then
  echo "ERROR: Restore replaces CouchDB data and/or extracts vault files. Re-run with --yes to confirm." >&2
  exit 1
fi

if [ "${RESTORE_COUCHDB}" -eq 1 ]; then
  load_couchdb_secrets
  : "${COUCHDB_PASSWORD:?COUCHDB_PASSWORD could not be loaded from OCI Vault}"
  if [ ! -f "${BACKUP_DIR_ARG}/couchdb-data.tar.gz" ]; then
    echo "ERROR: Missing ${BACKUP_DIR_ARG}/couchdb-data.tar.gz" >&2
    exit 1
  fi
fi

if [ "${RESTORE_VAULT}" -eq 1 ]; then
  if [ -z "${TARGET_VAULT}" ]; then
    echo "ERROR: Specify --target-vault <dest_dir> (or pass --couchdb-only)." >&2
    exit 1
  fi
  if [ ! -f "${BACKUP_DIR_ARG}/vault-markdown.tar.gz" ]; then
    echo "ERROR: Missing ${BACKUP_DIR_ARG}/vault-markdown.tar.gz" >&2
    exit 1
  fi
  if [ -d "${TARGET_VAULT}" ] && [ -n "$(ls -A "${TARGET_VAULT}" 2>/dev/null || true)" ] && [ "${FORCE_OVERWRITE}" -ne 1 ]; then
    echo "ERROR: Target vault '${TARGET_VAULT}' is not empty. Pass a fresh directory or --force-overwrite." >&2
    exit 1
  fi
fi

# 1. Restore CouchDB data
if [ "${RESTORE_COUCHDB}" -eq 1 ]; then
  echo "==> [1/2] Restoring CouchDB data to ${SSH_HOST}:${REMOTE_DIR}..."
  ssh "${SSH_HOST}" "cd '${REMOTE_DIR}' && docker compose stop couchdb >/dev/null"

  # Replace data/ atomically via temp extraction dir and preserve ownership from existing container
  ssh "${SSH_HOST}" "set -euo pipefail
    rm -rf '${REMOTE_DIR}/.restore-tmp'
    mkdir -p '${REMOTE_DIR}/.restore-tmp'
    tar -C '${REMOTE_DIR}/.restore-tmp' -xzf -
    # Match UID/GID of CouchDB data directory (default 5984:5984 in official image)
    OWNER=\"\$(stat -c '%u:%g' '${REMOTE_DIR}/data' 2>/dev/null || echo '5984:5984')\"
    sudo rm -rf '${REMOTE_DIR}/data.prev'
    sudo mv '${REMOTE_DIR}/data' '${REMOTE_DIR}/data.prev'
    sudo mv '${REMOTE_DIR}/.restore-tmp/data' '${REMOTE_DIR}/data'
    if [ -f '${REMOTE_DIR}/.restore-tmp/etc/local.d/livesync.ini' ]; then
      sudo cp '${REMOTE_DIR}/.restore-tmp/etc/local.d/livesync.ini' '${REMOTE_DIR}/etc/local.d/livesync.ini'
      sudo chown \"\${OWNER}\" '${REMOTE_DIR}/etc/local.d/livesync.ini'
      sudo chmod 644 '${REMOTE_DIR}/etc/local.d/livesync.ini'
    fi
    sudo chown -R \"\${OWNER}\" '${REMOTE_DIR}/data'
    sudo rm -rf '${REMOTE_DIR}/data.prev' '${REMOTE_DIR}/.restore-tmp'
  " < "${BACKUP_DIR_ARG}/couchdb-data.tar.gz"

  echo "==> Starting CouchDB and waiting for readiness..."
  ssh "${SSH_HOST}" "sudo bash -c 'set -a && . /run/obsidian-sync/couchdb.env && set +a && cd '\''${REMOTE_DIR}'\'' && docker compose start couchdb >/dev/null && for i in \$(seq 1 30); do curl -fsS -u \"\${COUCHDB_USER}:\${COUCHDB_PASSWORD}\" http://127.0.0.1:5984/_up >/dev/null 2>&1 && exit 0; sleep 2; done; echo '\''ERROR: CouchDB failed to start after restore'\'' >&2; exit 1'"

  if [ -f "${BACKUP_DIR_ARG}/couchdb-meta.json" ]; then
    EXPECTED_DOCS="$(jq -r '.doc_count' "${BACKUP_DIR_ARG}/couchdb-meta.json")"
    ACTUAL_DOCS="$({
      printf 'export COUCHDB_USER=%q\n' "${COUCHDB_USER}"
      printf 'export COUCHDB_PASSWORD=%q\n' "${COUCHDB_PASSWORD}"
      printf 'export COUCHDB_DATABASE=%q\n' "${COUCHDB_DATABASE}"
      cat <<'CHECK_EOF'
curl -fsS -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" "http://127.0.0.1:5984/${COUCHDB_DATABASE}" | jq -r '.doc_count'
CHECK_EOF
    } | ssh "${SSH_HOST}" 'bash -s')"
    echo "    CouchDB doc_count check: expected=${EXPECTED_DOCS}, actual=${ACTUAL_DOCS}"
    if [ "${EXPECTED_DOCS}" != "${ACTUAL_DOCS}" ]; then
      echo "ERROR: doc_count mismatch after restore!" >&2
      exit 1
    fi
    echo "    PASS: CouchDB doc_count matches backup metadata."
  fi
fi

# 2. Restore plain Markdown vault
if [ "${RESTORE_VAULT}" -eq 1 ]; then
  echo "==> [2/2] Extracting plain Markdown vault to '${TARGET_VAULT}'..."
  mkdir -p "${TARGET_VAULT}"
  tar -C "${TARGET_VAULT}" -xzf "${BACKUP_DIR_ARG}/vault-markdown.tar.gz"

  if [ -f "${BACKUP_DIR_ARG}/vault-manifest.sha256" ]; then
    echo "    Verifying SHA-256 manifest of restored Markdown files..."
    (
      cd "${TARGET_VAULT}"
      shasum -a 256 -c "${BACKUP_DIR_ARG}/vault-manifest.sha256" >/dev/null
    )
    MD_COUNT="$(wc -l < "${BACKUP_DIR_ARG}/vault-manifest.sha256" | tr -d ' ')"
    echo "    PASS: Verified ${MD_COUNT} Markdown files."
  fi
fi

echo "==> Restore completed successfully."
