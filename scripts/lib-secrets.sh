#!/usr/bin/env bash
# Shared helper library for reading/writing project secrets in OCI Vault.
# Source this file from local scripts; never execute directly.

_SECRETS_REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

_resolve_oci_vault_context() {
  if [ -f "${_SECRETS_REPO_ROOT}/.env" ]; then
    set -a
    # shellcheck disable=SC1091
    source "${_SECRETS_REPO_ROOT}/.env"
    set +a
  fi

  OCI_CONFIG_PROFILE="${OCI_CONFIG_PROFILE:-DEFAULT}"
  COUCHDB_SECRET_NAME="${COUCHDB_SECRET_NAME:-obsidian-couchdb-password}"

  if [ -z "${OCI_COMPARTMENT_OCID:-}" ] && [ -f "${_SECRETS_REPO_ROOT}/terraform/oci/terraform.tfvars" ]; then
    OCI_COMPARTMENT_OCID="$(grep -E '^[[:space:]]*compartment_ocid[[:space:]]*=' "${_SECRETS_REPO_ROOT}/terraform/oci/terraform.tfvars" | head -n1 | cut -d'"' -f2 || true)"
  fi

  if [ -z "${OCI_VAULT_ID:-}" ] && [ -d "${_SECRETS_REPO_ROOT}/terraform/oci/.terraform" ]; then
    OCI_VAULT_ID="$(terraform -chdir="${_SECRETS_REPO_ROOT}/terraform/oci" output -raw vault_id 2>/dev/null || true)"
  fi

  if [ -z "${OCI_VAULT_KEY_ID:-}" ] && [ -d "${_SECRETS_REPO_ROOT}/terraform/oci/.terraform" ]; then
    OCI_VAULT_KEY_ID="$(terraform -chdir="${_SECRETS_REPO_ROOT}/terraform/oci" output -raw vault_secrets_key_id 2>/dev/null || true)"
  fi

  export OCI_CONFIG_PROFILE OCI_COMPARTMENT_OCID OCI_VAULT_ID OCI_VAULT_KEY_ID COUCHDB_SECRET_NAME
}

oci_secret_id_by_name() {
  local secret_name="$1"
  _resolve_oci_vault_context
  : "${OCI_COMPARTMENT_OCID:?OCI_COMPARTMENT_OCID is required}"
  : "${OCI_VAULT_ID:?OCI_VAULT_ID is required — run 'make oci-apply' first}"

  oci vault secret list \
    --profile "${OCI_CONFIG_PROFILE}" \
    --compartment-id "${OCI_COMPARTMENT_OCID}" \
    --vault-id "${OCI_VAULT_ID}" \
    --name "${secret_name}" \
    --lifecycle-state ACTIVE \
    --query 'data[0].id' \
    --raw-output 2>/dev/null | grep -v '^null$' || true
}

oci_secret_get() {
  local secret_name="$1"
  _resolve_oci_vault_context
  : "${OCI_VAULT_ID:?OCI_VAULT_ID is required — run 'make oci-apply' first}"

  local b64
  b64="$(oci secrets secret-bundle get-secret-bundle-by-name \
    --profile "${OCI_CONFIG_PROFILE}" \
    --vault-id "${OCI_VAULT_ID}" \
    --secret-name "${secret_name}" \
    --query 'data."secret-bundle-content".content' \
    --raw-output 2>/dev/null)" || return 1

  if [ -z "${b64}" ] || [ "${b64}" = "null" ]; then
    return 1
  fi

  printf '%s' "${b64}" | base64 --decode | tr -d '\r'
}

oci_secret_put() {
  local secret_name="$1"
  local plaintext_value="$2"
  local description="${3:-Managed by oci-infra}"
  _resolve_oci_vault_context
  : "${OCI_COMPARTMENT_OCID:?OCI_COMPARTMENT_OCID is required}"
  : "${OCI_VAULT_ID:?OCI_VAULT_ID is required — run 'make oci-apply' first}"
  : "${OCI_VAULT_KEY_ID:?OCI_VAULT_KEY_ID is required — run 'make oci-apply' first}"

  local b64_content existing_id tmp_json
  b64_content="$(printf '%s' "${plaintext_value}" | base64 | tr -d '\n')"
  existing_id="$(oci_secret_id_by_name "${secret_name}")"

  tmp_json="$(mktemp "${TMPDIR:-/tmp}/oci-secret.XXXXXX")"
  chmod 600 "${tmp_json}"
  # shellcheck disable=SC2064
  trap "rm -f '${tmp_json}'" RETURN

  if [ -n "${existing_id}" ]; then
    jq -n \
      --arg secretId "${existing_id}" \
      --arg content "${b64_content}" \
      '{secretId: $secretId, secretContentContent: $content, secretContentStage: "CURRENT"}' \
      > "${tmp_json}"

    oci vault secret update-base64 \
      --profile "${OCI_CONFIG_PROFILE}" \
      --from-json "file://${tmp_json}" \
      --wait-for-state ACTIVE >/dev/null
    echo "    Updated secret '${secret_name}' (new CURRENT version)."
  else
    jq -n \
      --arg compartmentId "${OCI_COMPARTMENT_OCID}" \
      --arg vaultId "${OCI_VAULT_ID}" \
      --arg keyId "${OCI_VAULT_KEY_ID}" \
      --arg secretName "${secret_name}" \
      --arg description "${description}" \
      --arg content "${b64_content}" \
      '{compartmentId: $compartmentId, vaultId: $vaultId, keyId: $keyId, secretName: $secretName, description: $description, secretContentContent: $content, secretContentStage: "CURRENT"}' \
      > "${tmp_json}"

    oci vault secret create-base64 \
      --profile "${OCI_CONFIG_PROFILE}" \
      --from-json "file://${tmp_json}" \
      --wait-for-state ACTIVE >/dev/null
    echo "    Created secret '${secret_name}'."
  fi
}

load_couchdb_secrets() {
  _resolve_oci_vault_context
  if [ -z "${COUCHDB_PASSWORD:-}" ]; then
    if ! COUCHDB_PASSWORD="$(oci_secret_get "${COUCHDB_SECRET_NAME}")"; then
      echo "ERROR: Could not fetch '${COUCHDB_SECRET_NAME}' from OCI Vault. Run 'make secrets-set' first." >&2
      return 1
    fi
    export COUCHDB_PASSWORD
  fi
}

load_tailscale_secrets() {
  _resolve_oci_vault_context
  if [ -z "${TAILSCALE_OAUTH_CLIENT_ID:-}" ]; then
    TAILSCALE_OAUTH_CLIENT_ID="$(oci_secret_get "tailscale-oauth-client-id" 2>/dev/null || true)"
  fi
  if [ -z "${TAILSCALE_OAUTH_CLIENT_SECRET:-}" ]; then
    TAILSCALE_OAUTH_CLIENT_SECRET="$(oci_secret_get "tailscale-oauth-client-secret" 2>/dev/null || true)"
  fi
  if [ -z "${TAILSCALE_OAUTH_CLIENT_ID:-}" ] && [ -z "${TAILSCALE_API_KEY:-}" ]; then
    TAILSCALE_API_KEY="$(oci_secret_get "tailscale-api-key" 2>/dev/null || true)"
  fi
  export TAILSCALE_OAUTH_CLIENT_ID TAILSCALE_OAUTH_CLIENT_SECRET TAILSCALE_API_KEY
}
