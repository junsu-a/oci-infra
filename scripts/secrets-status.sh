#!/usr/bin/env bash
# Display metadata/status of OCI Vault secrets without printing values.
#
# Flags:
#   --print-couchdb-password   Print only obsidian-couchdb-password (for client setup)
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "${REPO_ROOT}/scripts/lib-secrets.sh"

_resolve_oci_vault_context

if [ "${1:-}" = "--print-couchdb-password" ]; then
  oci_secret_get "${COUCHDB_SECRET_NAME}"
  echo ""
  exit 0
fi

: "${OCI_COMPARTMENT_OCID:?OCI_COMPARTMENT_OCID is required}"
: "${OCI_VAULT_ID:?OCI_VAULT_ID is required — run 'make oci-apply' first}"

echo "OCI Vault: ${OCI_VAULT_ID}"
for name in "${COUCHDB_SECRET_NAME}" "tailscale-oauth-client-id" "tailscale-oauth-client-secret"; do
  id="$(oci_secret_id_by_name "${name}")"
  if [ -n "${id}" ]; then
    ver="$(oci secrets secret-bundle get-secret-bundle-by-name \
      --profile "${OCI_CONFIG_PROFILE}" \
      --vault-id "${OCI_VAULT_ID}" \
      --secret-name "${name}" \
      --query 'data."version-number"' \
      --raw-output 2>/dev/null || echo "?")"
    printf "  %-32s ACTIVE  (version %s)\n" "${name}" "${ver}"
  else
    printf "  %-32s MISSING\n" "${name}"
  fi
done
