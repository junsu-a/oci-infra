#!/usr/bin/env bash
# Dual-layer backup for self-hosted Obsidian LiveSync:
#   1. Consistent CouchDB 3.5 data snapshot from the OCI VM (over SSH)
#   2. Plain Markdown files + attachments from the MacBook local Obsidian vault (read-only)
#
# Usage:
#   ./scripts/backup.sh [--vault-path <dir>] [--backup-root <dir>] [--skip-vault] [--prune]
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "${REPO_ROOT}/scripts/lib-secrets.sh"
_resolve_oci_vault_context

SSH_HOST="${SSH_HOST:-oci-arm}"
REMOTE_DIR="/opt/apps/obsidian-sync"
COUCHDB_USER="${COUCHDB_USER:-obsidian_admin}"
COUCHDB_DATABASE="${COUCHDB_DATABASE:-obsidian}"
VAULT_PATH="${OBSIDIAN_VAULT_PATH:-}"
BACKUP_ROOT="${BACKUP_DIR:-${REPO_ROOT}/backups}"
KEEP_COUNT="${BACKUP_KEEP_COUNT:-14}"
SKIP_VAULT=0
DO_PRUNE=0

while [ $# -gt 0 ]; do
  case "$1" in
    --vault-path)
      VAULT_PATH="$2"
      shift 2
      ;;
    --backup-root)
      BACKUP_ROOT="$2"
      shift 2
      ;;
    --skip-vault)
      SKIP_VAULT=1
      shift
      ;;
    --prune)
      DO_PRUNE=1
      shift
      ;;
    -h|--help)
      sed -n '2,8p' "$0"
      exit 0
      ;;
    *)
      echo "ERROR: Unknown argument '$1'." >&2
      exit 2
      ;;
  esac
done

load_couchdb_secrets
: "${COUCHDB_PASSWORD:?COUCHDB_PASSWORD could not be loaded from OCI Vault}"

if [ "${SKIP_VAULT}" -eq 0 ]; then
  if [ -z "${VAULT_PATH}" ]; then
    echo "ERROR: OBSIDIAN_VAULT_PATH is not set. Set it in .env, pass --vault-path <dir>, or pass --skip-vault explicitly." >&2
    exit 1
  fi
  if [ ! -d "${VAULT_PATH}" ]; then
    echo "ERROR: Vault directory '${VAULT_PATH}' does not exist." >&2
    exit 1
  fi
fi

# Resolve relative BACKUP_ROOT relative to repo root
if [[ "${BACKUP_ROOT}" != /* ]]; then
  BACKUP_ROOT="${REPO_ROOT}/${BACKUP_ROOT#./}"
fi

TIMESTAMP="$(date -u +%Y%m%d-%H%M%S)"
DEST_DIR="${BACKUP_ROOT}/${TIMESTAMP}"
mkdir -p "${DEST_DIR}"
chmod 700 "${BACKUP_ROOT}" "${DEST_DIR}"

echo "==> Starting backup into ${DEST_DIR}"

# 1. CouchDB snapshot (commit -> metadata -> stop -> tar -> restart -> wait healthy)
echo "==> [1/2] Flushing CouchDB and capturing metadata on ${SSH_HOST}..."
{
  printf 'export REMOTE_DIR=%q\n' "${REMOTE_DIR}"
  printf 'export COUCHDB_USER=%q\n' "${COUCHDB_USER}"
  printf 'export COUCHDB_PASSWORD=%q\n' "${COUCHDB_PASSWORD}"
  printf 'export COUCHDB_DATABASE=%q\n' "${COUCHDB_DATABASE}"
  cat <<'REMOTE_META'
set -euo pipefail
curl -fsS -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" \
  -H 'Content-Type: application/json' \
  -X POST "http://127.0.0.1:5984/${COUCHDB_DATABASE}/_ensure_full_commit" >/dev/null
curl -fsS -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" \
  "http://127.0.0.1:5984/${COUCHDB_DATABASE}"
REMOTE_META
} | ssh "${SSH_HOST}" 'bash -s' > "${DEST_DIR}/couchdb-meta.json"
chmod 600 "${DEST_DIR}/couchdb-meta.json"
DOC_COUNT="$(jq -r '.doc_count' "${DEST_DIR}/couchdb-meta.json")"
echo "    Database '${COUCHDB_DATABASE}' doc_count=${DOC_COUNT}"

echo "==> Stopping CouchDB briefly to take a consistent data archive..."
BACKUP_ARCHIVE_PATH="${DEST_DIR}/couchdb-data.tar.gz"
restart_couchdb() {
  ssh "${SSH_HOST}" "sudo bash -c 'set -a && . /run/obsidian-sync/couchdb.env && set +a && cd '\''${REMOTE_DIR}'\'' && docker compose start couchdb >/dev/null && for i in \$(seq 1 30); do curl -fsS -u \"\${COUCHDB_USER}:\${COUCHDB_PASSWORD}\" http://127.0.0.1:5984/_up >/dev/null 2>&1 && exit 0; sleep 2; done; exit 1'" || true
}
trap restart_couchdb EXIT

ssh "${SSH_HOST}" "cd '${REMOTE_DIR}' && docker compose stop couchdb >/dev/null && tar -C '${REMOTE_DIR}' -czf - data etc/local.d/livesync.ini" > "${BACKUP_ARCHIVE_PATH}"
chmod 600 "${BACKUP_ARCHIVE_PATH}"

echo "==> Restarting CouchDB on ${SSH_HOST}..."
ssh "${SSH_HOST}" "sudo bash -c 'set -a && . /run/obsidian-sync/couchdb.env && set +a && cd '\''${REMOTE_DIR}'\'' && docker compose start couchdb >/dev/null && for i in \$(seq 1 30); do curl -fsS -u \"\${COUCHDB_USER}:\${COUCHDB_PASSWORD}\" http://127.0.0.1:5984/_up >/dev/null 2>&1 && exit 0; sleep 2; done; echo '\''ERROR: CouchDB did not recover'\'' >&2; exit 1'"
trap - EXIT
echo "    Saved ${BACKUP_ARCHIVE_PATH} ($(du -h "${BACKUP_ARCHIVE_PATH}" | awk '{print $1}'))"

# 2. Plain Markdown vault snapshot (read-only)
if [ "${SKIP_VAULT}" -eq 0 ]; then
  echo "==> [2/2] Archiving plain Markdown vault from '${VAULT_PATH}' (read-only)..."
  VAULT_ARCHIVE="${DEST_DIR}/vault-markdown.tar.gz"
  MANIFEST_FILE="${DEST_DIR}/vault-manifest.sha256"

  tar -C "${VAULT_PATH}" \
    --exclude='.DS_Store' \
    --exclude='.obsidian/workspace*' \
    --exclude='.trash' \
    -czf "${VAULT_ARCHIVE}" .
  chmod 600 "${VAULT_ARCHIVE}"

  (
    cd "${VAULT_PATH}"
    find . -type f -name '*.md' -not -path './.trash/*' | LC_ALL=C sort | while IFS= read -r f; do
      shasum -a 256 "$f"
    done
  ) > "${MANIFEST_FILE}"
  chmod 600 "${MANIFEST_FILE}"
  MD_COUNT="$(wc -l < "${MANIFEST_FILE}" | tr -d ' ')"
  echo "    Saved ${VAULT_ARCHIVE} ($(du -h "${VAULT_ARCHIVE}" | awk '{print $1}'), ${MD_COUNT} Markdown files)"
else
  echo "==> [2/2] Skipped vault backup (--skip-vault)."
fi

# 3. Optional retention pruning
if [ "${DO_PRUNE}" -eq 1 ]; then
  echo "==> Pruning backups older than the newest ${KEEP_COUNT} snapshots..."
  ls -1d "${BACKUP_ROOT}"/[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9] 2>/dev/null \
    | sort -r \
    | tail -n "+$((KEEP_COUNT + 1))" \
    | while IFS= read -r old_dir; do
        echo "    Removing old backup: ${old_dir}"
        rm -rf "${old_dir}"
      done
fi

echo "==> Backup completed: ${DEST_DIR}"
