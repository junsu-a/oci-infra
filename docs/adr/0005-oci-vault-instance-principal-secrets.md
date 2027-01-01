# ADR 0005: Always Free OCI Vault + VM Instance Principal Secrets

- **Status**: Accepted

## Context
Storing Tailscale OAuth credentials and the CouchDB admin password in a local plaintext `.env` file creates secret sprawl across laptops, risks accidental leaks, and requires re-entering secrets when changing machines.

## Decision
Use **OCI Vault** (Always Free `DEFAULT` virtual vault + `SOFTWARE` AES-256 master key, up to 150 secrets free) managed structurally by `terraform/oci/vault.tf`, while populating secret values out-of-band via `make secrets-set` so plaintext values never enter Terraform state.
- **MacBook**: Local scripts load secrets into memory at runtime via `scripts/lib-secrets.sh` using existing `~/.oci/config` authentication.
- **VM (Option 2)**: `arm-dev-vm` authenticates via **OCI Instance Principal** (Identity Domains dynamic resource group `Default/arm-dev-vm-dg` + IAM policy restricted strictly to `target.secret.name = 'obsidian-couchdb-password'`). `obsidian-sync.service` fetches the password at start into RAM-backed `/run/obsidian-sync/couchdb.env` (`tmpfs`, mode `0600`), with no `/opt/apps/obsidian-sync/.env` on disk.
- **Tailscale OAuth credentials** are never exposed to the VM; only your MacBook uses them during `make tailscale-apply`.

## Consequences
- Zero secrets in `.env`, Git, or Terraform state, and switching MacBooks only requires restoring `~/.oci/` and `~/.ssh/`.
- No OCI API key file exists on the VM.
- Tradeoffs: VM requires `/opt/oci-sdk` (`oci` Python SDK venv) and outbound HTTPS to OCI Vault on start/reload; CouchDB still persists its PBKDF2-hashed admin credential in `etc/local.d/docker.ini`; Vault deletions have a minimum 7-day pending-deletion window.
