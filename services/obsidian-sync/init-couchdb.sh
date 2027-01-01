#!/usr/bin/env bash
# Idempotent CouchDB 3.5 initialization for Obsidian Self-hosted LiveSync.
# Runs ON the VM inside /opt/apps/obsidian-sync after `docker compose up -d`.
# Mirrors settings applied by upstream vrtmrz/obsidian-livesync utils/couchdb/provision.ts.
set -euo pipefail

APP_DIR="${APP_DIR:-/opt/apps/obsidian-sync}"
ENV_FILE="${ENV_FILE:-/run/obsidian-sync/couchdb.env}"
CONFIG_FILE="${APP_DIR}/config.env"
BASE_URL="${COUCHDB_URL:-http://127.0.0.1:5984}"

if [ -f "${CONFIG_FILE}" ]; then
  set -a
  # shellcheck disable=SC1090
  source "${CONFIG_FILE}"
  set +a
fi

if [ -f "${ENV_FILE}" ]; then
  set -a
  # shellcheck disable=SC1090
  source "${ENV_FILE}"
  set +a
fi

: "${COUCHDB_USER:?COUCHDB_USER must be set in ${ENV_FILE}}"
: "${COUCHDB_PASSWORD:?COUCHDB_PASSWORD must be set in ${ENV_FILE}}"
COUCHDB_DATABASE="${COUCHDB_DATABASE:-obsidian}"

if ! [[ "${COUCHDB_DATABASE}" =~ ^[a-z][a-z0-9_\$\(\)\+-]*$ ]]; then
  echo "ERROR: Invalid CouchDB database name '${COUCHDB_DATABASE}'." >&2
  exit 1
fi

echo "==> Waiting for CouchDB at ${BASE_URL}/_up ..."
for i in $(seq 1 30); do
  if curl -fsS -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" "${BASE_URL}/_up" >/dev/null 2>&1; then
    break
  fi
  if [ "$i" -eq 30 ]; then
    echo "ERROR: CouchDB did not become ready in time." >&2
    exit 1
  fi
  sleep 2
done

AUTH_CURL=(curl -sS -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}")

put_config() {
  local key="$1"
  local json_val="$2"
  local status
  status="$("${AUTH_CURL[@]}" -o /tmp/couch-resp.json -w '%{http_code}' \
    -X PUT "${BASE_URL}/_node/_local/_config/${key}" \
    -H 'Content-Type: application/json' \
    -d "${json_val}")"
  if [ "${status}" -lt 200 ] || [ "${status}" -ge 300 ]; then
    echo "ERROR: Failed to set config ${key} (HTTP ${status}): $(cat /tmp/couch-resp.json)" >&2
    rm -f /tmp/couch-resp.json
    exit 1
  fi
  rm -f /tmp/couch-resp.json
}

ensure_db() {
  local db="$1"
  local status
  status="$("${AUTH_CURL[@]}" -o /tmp/couch-resp.json -w '%{http_code}' \
    -X PUT "${BASE_URL}/${db}")"
  case "${status}" in
    201|202|412) ;;
    *)
      echo "ERROR: Failed to ensure database '${db}' (HTTP ${status}): $(cat /tmp/couch-resp.json)" >&2
      rm -f /tmp/couch-resp.json
      exit 1
      ;;
  esac
  rm -f /tmp/couch-resp.json
}

echo "==> Ensuring single-node cluster setup..."
SETUP_BODY="$(printf '{"action":"enable_single_node","username":"%s","password":"%s","bind_address":"0.0.0.0","port":5984,"singlenode":true}' \
  "${COUCHDB_USER}" "${COUCHDB_PASSWORD}")"
SETUP_STATUS="$("${AUTH_CURL[@]}" -o /tmp/couch-resp.json -w '%{http_code}' \
  -X POST "${BASE_URL}/_cluster_setup" \
  -H 'Content-Type: application/json' \
  -d "${SETUP_BODY}")"
case "${SETUP_STATUS}" in
  200|201)
    echo "    Single-node cluster setup completed."
    ;;
  400|409)
    if grep -qiE 'already|finished' /tmp/couch-resp.json; then
      echo "    Single-node cluster already initialized."
    else
      echo "ERROR: _cluster_setup returned HTTP ${SETUP_STATUS}: $(cat /tmp/couch-resp.json)" >&2
      rm -f /tmp/couch-resp.json
      exit 1
    fi
    ;;
  *)
    echo "ERROR: _cluster_setup returned HTTP ${SETUP_STATUS}: $(cat /tmp/couch-resp.json)" >&2
    rm -f /tmp/couch-resp.json
    exit 1
    ;;
esac
rm -f /tmp/couch-resp.json

# Ensure CouchDB 3.x system databases exist
for sysdb in _users _replicator _global_changes; do
  ensure_db "${sysdb}"
done

echo "==> Applying runtime LiveSync configuration..."
put_config "couchdb/single_node" '"true"'
put_config "couchdb/max_document_size" '"50000000"'
put_config "chttpd/require_valid_user" '"true"'
put_config "chttpd/max_http_request_size" '"4294967296"'
put_config "chttpd/enable_cors" '"true"'
put_config "chttpd_auth/require_valid_user" '"true"'
put_config "httpd/WWW-Authenticate" '"Basic realm=\"couchdb\""'
put_config "httpd/enable_cors" '"true"'
put_config "cors/credentials" '"true"'
put_config "cors/origins" '"app://obsidian.md,capacitor://localhost,http://localhost,https://localhost"'
put_config "cors/headers" '"accept, authorization, content-type, origin, referer"'
put_config "cors/methods" '"GET, PUT, POST, HEAD, DELETE"'
put_config "cors/max_age" '"3600"'

echo "==> Ensuring database '${COUCHDB_DATABASE}' exists..."
ensure_db "${COUCHDB_DATABASE}"

echo "==> CouchDB initialization complete for database '${COUCHDB_DATABASE}'."
