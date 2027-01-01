# CLAUDE.md

Guidance for AI coding agents working in `oci-infra`.

## Layout & State

- `terraform/oci/` — OCI VCN, zero-trust SL (TCP/22 from `allowed_ssh_cidr` only), Always Free `VM.Standard.A1.Flex` (`2 OCPU / 12 GB`), Reserved IP, `$1/mo` budget, Always Free OCI Vault (`DEFAULT` + `SOFTWARE` AES-256 key), Dynamic Resource Group (`arm-dev-vm-dg`), scoped IAM policy (`target.secret.name = 'obsidian-couchdb-password'`). State key: `oci/terraform.tfstate`.
- `terraform/tailscale/` — MagicDNS, tagged preauthorized VM auth key (`tag:personal-prod`), opt-in ACL (`manage_acl = false`). State key: `tailscale/terraform.tfstate`.
- `services/obsidian-sync/` — `couchdb:3.5` bound to `127.0.0.1:5984`, `obsidian-sync.service` fetching `obsidian-couchdb-password` via Instance Principal into RAM-backed `/run/obsidian-sync/couchdb.env` (`tmpfs`, `0600`).
- `scripts/lib-secrets.sh`, `scripts/secrets-set.sh`, `scripts/secrets-status.sh` — OCI Vault helpers (never store secrets in `.env` or Terraform state).
- `cloud-init/cloud-init.yaml` — Keeps clean-VM parity with `scripts/provision-*.sh` and `/opt/oci-sdk`.

## Key Commands

- `make fmt` / `make validate` — Format & validate both Terraform stacks.
- `make secrets-set` / `make secrets-status` / `make couchdb-password` — Manage secrets in OCI Vault.
- `make tailscale-plan` / `make tailscale-apply` — Loads Tailscale OAuth creds from OCI Vault in memory.
- `make deploy` / `make verify` — Deploy/update CouchDB + Instance Principal + Tailscale Serve and verify.
- `make backup` / `make restore BACKUP_DIR=... TARGET_VAULT=...` — Dual-layer backup/restore.

## Hard Invariants

1. **Never replace `arm-dev-vm` casually** (`us-sanjose-1` has 1 AD; keep `lifecycle.ignore_changes` on `user_data` and `source_id`).
2. **Never store secrets in `.env`, Git, or Terraform state** — all secrets live in OCI Vault; VM uses Instance Principal to read **only** `obsidian-couchdb-password` into `/run/obsidian-sync/couchdb.env` (`tmpfs`).
3. **Never expose CouchDB publicly** (`127.0.0.1:5984:5984` only, no public ingress rules).
4. **Never overwrite tailnet ACL blindly** (`manage_acl = false` until user reviews `make tailscale-acl-show`).
5. **Stay within Always Free** (`DEFAULT` Vault + `SOFTWARE` key, A1 2 OCPU / 12 GB, bucket < 20 GB).
6. **Never touch the user's real Obsidian vault** during testing.
7. **Public repo hygiene**: `junsu-a/oci-infra` is **public** — never commit real tailnet domains, public/home IPs, personal device hostnames, emails, Object Storage namespaces, or OCIDs.
