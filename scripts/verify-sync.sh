#!/usr/bin/env bash
# Verify CouchDB loopback binding, auth, CORS, public internet isolation,
# and (once Tailscale is authenticated) tailnet HTTPS reachability.
#
# Flags:
#   --strict-tailnet   Fail instead of marking TODO/SKIP if Tailscale is not yet joined
set -euo pipefail

STRICT_TAILNET=0
for arg in "$@"; do
  case "${arg}" in
    --strict-tailnet) STRICT_TAILNET=1 ;;
    *)
      echo "Unknown argument: ${arg}" >&2
      exit 2
      ;;
  esac
done

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "${REPO_ROOT}/scripts/lib-secrets.sh"
load_couchdb_secrets

SSH_HOST="${SSH_HOST:-oci-arm}"
COUCHDB_USER="${COUCHDB_USER:-obsidian_admin}"
COUCHDB_DATABASE="${COUCHDB_DATABASE:-obsidian}"
: "${COUCHDB_PASSWORD:?COUCHDB_PASSWORD could not be loaded from OCI Vault}"

echo "=== [1/3] VM internal checks (runtime tmpfs env, container, loopback bind, auth, CORS) ==="
{
  printf 'export COUCHDB_USER=%q\n' "${COUCHDB_USER}"
  printf 'export COUCHDB_PASSWORD=%q\n' "${COUCHDB_PASSWORD}"
  printf 'export COUCHDB_DATABASE=%q\n' "${COUCHDB_DATABASE}"
  cat <<'REMOTE_EOF'
set -euo pipefail

# 1a. Verify no plaintext .env on disk and runtime env lives on tmpfs (0600)
if [ -e /opt/apps/obsidian-sync/.env ]; then
  echo "FAIL: Legacy /opt/apps/obsidian-sync/.env still exists on disk!" >&2
  exit 1
fi
RUNTIME_ENV="/run/obsidian-sync/couchdb.env"
FSTYPE="$(df -T /run/obsidian-sync | awk 'NR==2 {print $2}')"
MODE="$(sudo stat -c '%a' "${RUNTIME_ENV}")"
echo "Runtime env: ${RUNTIME_ENV} (fs=${FSTYPE}, mode=${MODE})"
test "${FSTYPE}" = "tmpfs"
test "${MODE}" = "600"
echo "PASS: CouchDB runtime env is RAM-backed (tmpfs, 0600) with no .env on disk."

# 1b. Container health
HEALTH="$(docker inspect --format '{{.State.Health.Status}}' obsidian-couchdb)"
echo "Container health: ${HEALTH}"
test "${HEALTH}" = "healthy"

# 1b. Strictly loopback-only binding on port 5984
LISTENERS="$(ss -tlnH '( sport = :5984 )')"
echo "Port 5984 listeners:"
echo "${LISTENERS}"
if [ -z "${LISTENERS}" ]; then
  echo "FAIL: Nothing listening on port 5984" >&2
  exit 1
fi
NON_LOOPBACK="$(echo "${LISTENERS}" | awk '$4 !~ /^127\.0\.0\.1:5984$/ {print}')"
if [ -n "${NON_LOOPBACK}" ]; then
  echo "FAIL: Port 5984 is bound to non-loopback address(es): ${NON_LOOPBACK}" >&2
  exit 1
fi
echo "PASS: Port 5984 is bound strictly to 127.0.0.1"

# 1c. Unauthenticated request rejected (401)
UNAUTH_CODE="$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:5984/${COUCHDB_DATABASE}")"
echo "Unauthenticated GET /${COUCHDB_DATABASE}: HTTP ${UNAUTH_CODE}"
test "${UNAUTH_CODE}" = "401"

# 1d. Authenticated request succeeds (200)
AUTH_CODE="$(curl -s -o /dev/null -w '%{http_code}' -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" "http://127.0.0.1:5984/${COUCHDB_DATABASE}")"
echo "Authenticated GET /${COUCHDB_DATABASE}: HTTP ${AUTH_CODE}"
test "${AUTH_CODE}" = "200"

# 1e. CORS preflight checks for Obsidian desktop & Android Capacitor origins
for ORIGIN in "app://obsidian.md" "capacitor://localhost"; do
  HEADERS="$(curl -sS -D - -o /dev/null -X OPTIONS "http://127.0.0.1:5984/${COUCHDB_DATABASE}" \
    -H "Origin: ${ORIGIN}" \
    -H "Access-Control-Request-Method: GET" \
    -H "Access-Control-Request-Headers: authorization,content-type")"
  echo "${HEADERS}" | grep -qi "^access-control-allow-origin: ${ORIGIN}" || {
    echo "FAIL: Missing Access-Control-Allow-Origin for ${ORIGIN}" >&2
    exit 1
  }
  echo "${HEADERS}" | grep -qi "^access-control-allow-credentials: true" || {
    echo "FAIL: Missing Access-Control-Allow-Credentials for ${ORIGIN}" >&2
    exit 1
  }
  echo "PASS: CORS preflight OK for ${ORIGIN}"
done
REMOTE_EOF
} | ssh "${SSH_HOST}" 'bash -s'

echo ""
echo "=== [2/3] Public internet negative verification ==="
PUBLIC_IP="$(terraform -chdir="${REPO_ROOT}/terraform/oci" output -raw instance_public_ip 2>/dev/null || true)"
if [ -z "${PUBLIC_IP}" ]; then
  PUBLIC_IP="$(ssh -G "${SSH_HOST}" | awk '/^hostname /{print $2; exit}')"
fi
echo "Testing public IP ${PUBLIC_IP} (ports 5984 and 443 must NOT be reachable)..."

for PORT in 5984 443; do
  if curl -sS --connect-timeout 3 -o /dev/null "http://${PUBLIC_IP}:${PORT}/_up" 2>/dev/null; then
    echo "FAIL: Public endpoint ${PUBLIC_IP}:${PORT} is reachable!" >&2
    exit 1
  fi
  if command -v nc >/dev/null 2>&1; then
    if nc -z -G 3 "${PUBLIC_IP}" "${PORT}" 2>/dev/null; then
      echo "FAIL: TCP port ${PORT} is open on public IP ${PUBLIC_IP}!" >&2
      exit 1
    fi
  fi
  echo "PASS: ${PUBLIC_IP}:${PORT} is NOT reachable from the public internet."
done

echo ""
echo "=== [3/3] Tailnet HTTPS positive verification ==="
TS_STATE="$(ssh "${SSH_HOST}" 'tailscale status --json 2>/dev/null | jq -r ".BackendState // \"Missing\""' || echo "Missing")"
if [ "${TS_STATE}" != "Running" ]; then
  echo "TODO/SKIP: Tailscale on ${SSH_HOST} is in state '${TS_STATE}' (not yet authenticated)."
  echo "           Complete docs/manual-setup.md, run 'make tailscale-apply && make deploy', then re-run 'make verify'."
  if [ "${STRICT_TAILNET}" -eq 1 ]; then
    exit 1
  fi
  exit 0
fi

FQDN="${TAILSCALE_FQDN:-}"
if [ -z "${FQDN}" ]; then
  FQDN="$(ssh "${SSH_HOST}" 'tailscale status --json | jq -r ".Self.DNSName // \"\"" | sed "s/\.$//"')"
fi

if [ -z "${FQDN}" ]; then
  echo "FAIL: Could not determine Tailscale FQDN." >&2
  exit 1
fi

echo "Checking tailnet HTTPS endpoint https://${FQDN} ..."
curl -fsS --connect-timeout 30 --max-time 60 --retry 2 --retry-delay 3 -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" "https://${FQDN}/_up" >/dev/null
echo "PASS: https://${FQDN}/_up reachable with valid TLS."

TS_UNAUTH="$(curl -s -o /dev/null -w '%{http_code}' "https://${FQDN}/${COUCHDB_DATABASE}")"
test "${TS_UNAUTH}" = "401"
echo "PASS: Unauthenticated https://${FQDN}/${COUCHDB_DATABASE} returned HTTP 401."

TS_AUTH="$(curl -s -o /dev/null -w '%{http_code}' -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" "https://${FQDN}/${COUCHDB_DATABASE}")"
test "${TS_AUTH}" = "200"
echo "PASS: Authenticated https://${FQDN}/${COUCHDB_DATABASE} returned HTTP 200."
