# Operations Runbook

Routine commands for deploying, upgrading, backing up, restoring, rotating secrets, and troubleshooting.

## Clean-VM Deploy (From Scratch)

Note: `us-sanjose-1` has a single AD (`US-SANJOSE-1-AD-1`) — check capacity risk before destroying an existing VM.

```bash
cp .env.example .env                    # non-secret config only
cp terraform/oci/terraform.tfvars.example terraform/oci/terraform.tfvars
make bootstrap-state                    # creates private versioned OCI state bucket
make oci-init && make oci-apply         # VCN, SL, A1 VM, OCI Vault, Dynamic Group, IAM policy
make secrets-set                        # store Tailscale OAuth creds & CouchDB pw in OCI Vault
make tailscale-init && make tailscale-apply
make deploy                             # deploys CouchDB 3.5 (Instance Principal), joins tailnet
make verify                             # verifies tmpfs env, loopback, auth, CORS, isolation, TLS
```

*(Routine `make oci-apply` will **not** destroy the VM when `cloud-init.yaml` or Ubuntu image versions change thanks to `lifecycle.ignore_changes`.)*

## Routine Deploy / Config Update

```bash
make deploy
make verify
```

`make deploy` preserves `/opt/apps/obsidian-sync/data/` and `etc/local.d/docker.ini`. On reboot, `obsidian-sync.service` re-fetches `obsidian-couchdb-password` from OCI Vault via Instance Principal into RAM-backed `/run/obsidian-sync/couchdb.env` (`tmpfs`, `0600`).

## Upgrading CouchDB

1. Take a backup first: `make backup`.
2. Update the image tag in [services/obsidian-sync/docker-compose.yml](../services/obsidian-sync/docker-compose.yml) if bumping minor versions (currently `couchdb:3.5`).
3. Run `make upgrade-couchdb` (pulls, restarts, verifies). Logs: `make logs`.

## Backup & Restore

Backups create `backups/<YYYYMMDD-HHMMSS>/` (`700`/`600`, gitignored) containing `couchdb-data.tar.gz`, `couchdb-meta.json`, `vault-markdown.tar.gz`, and `vault-manifest.sha256`.

```bash
make backup                                            # uses OBSIDIAN_VAULT_PATH from .env
make backup PRUNE=1                                    # keeps newest BACKUP_KEEP_COUNT (14)
make backup VAULT_PATH=/path/to/vault                  # ad hoc override
make restore BACKUP_DIR=backups/<ts> TARGET_VAULT=/path/to/fresh-vault
make restore BACKUP_DIR=backups/<ts>                   # CouchDB only
```

## Rotating Secrets (OCI Vault)

- **CouchDB password**: Run `make secrets-set` (rotate `obsidian-couchdb-password`), then `make deploy` (re-renders `/run/obsidian-sync/couchdb.env` and recreates CouchDB), then update Obsidian clients with `make couchdb-password`.
- **Tailscale OAuth client**: Generate a new OAuth client in Tailscale Admin Console, update in Vault with `make secrets-set`, verify with `make tailscale-plan`, then revoke the old client.
- **Tailscale node auth key**: `terraform -chdir=terraform/tailscale apply -replace='tailscale_tailnet_key.oci_vm'` (note `tag:personal-prod` nodes automatically disable device key expiry once joined).
- **OCI Vault deletion rule**: Deleted vaults/keys/secrets enter a minimum 7-day pending-deletion window; rotating a secret creates a new `CURRENT` version immediately.
- **E2EE passphrase**: Requires rebuilding the remote DB from MacBook primary vault; run `make backup` first.

## Troubleshooting

- **VM cannot fetch secret via Instance Principal**: Verify `arm-dev-vm` OCID matches `arm-dev-vm-dg` matching rule and `arm-dev-vm-secret-read` IAM policy allows `read secret-bundles ... where target.secret.name = 'obsidian-couchdb-password'`. Test on VM: `sudo /opt/apps/obsidian-sync/render-runtime-env.sh`.
- **OCI `Out of host capacity`**: `us-sanjose-1` has only `US-SANJOSE-1-AD-1`. Do not destroy a healthy VM casually.
- **OCI Idle Reclamation**: Free-tier Always Free VMs idle for 7 days can be reclaimed; PAYG with the `$1/mo` budget guardrail is safer. Always keep local `make backup` archives.
- **SSH stopped working after IP change**: Update `allowed_ssh_cidr` in `terraform/oci/terraform.tfvars` to `$(curl -s ifconfig.me)/32` and run `make oci-apply`.
