# oci-infra

Codified, Always Free-safe **OCI ARM64 (`VM.Standard.A1.Flex`)** infrastructure hosting **self-hosted Obsidian LiveSync** (CouchDB 3.5 + Tailscale Serve + OCI Vault Instance Principal secrets) alongside existing dev tooling (Kiro Crew, Neovim, GitHub CLI).

## Architecture

```mermaid
flowchart LR
  subgraph Devices["Personal Devices (<your-tailnet>.ts.net)"]
    Mac["MacBook (Obsidian + LiveSync)"]
    Phone["Android (Obsidian + LiveSync)"]
  end

  subgraph OCI["OCI Always Free (us-sanjose-1, 1 AD)"]
    VCN["VCN + Zero-Trust SL\n(Inbound: TCP/22 from admin /32 only)"]
    Vault[("OCI Vault (DEFAULT)\nSOFTWARE AES-256 key")]
    State[("OCI Object Storage\noci-infra-tfstate (private, versioned)")]
    subgraph VM["arm-dev-vm (A1.Flex 2 OCPU / 12 GB, tag:personal-prod)"]
      TS["Tailscale Serve\n(HTTPS :443, *.ts.net TLS)"]
      CDB["CouchDB 3.5 (Docker Compose)\n127.0.0.1:5984 only"]
      RunEnv["/run/obsidian-sync/couchdb.env\n(tmpfs, 0600)"]
      Data[("CouchDB Data\n/opt/apps/obsidian-sync/data")]
    end
  end

  Backup[("Local Backups\nbackups/ (CouchDB tar + plain .md)")]

  Mac -- "Tailnet HTTPS :443\n(E2EE chunks)" --> TS
  Phone -- "Tailnet HTTPS :443\n(E2EE chunks)" --> TS
  TS -- "http://127.0.0.1:5984" --> CDB
  CDB --> Data
  RunEnv -. "env_file (RAM only)" .-> CDB
  VM -- "Instance Principal\n(couchdb pw only)" --> Vault
  Mac -- "OCI API key\n(OAuth + couchdb pw)" --> Vault
  Mac -- "make backup (SSH + read-only vault)" --> Backup
  CDB -. "state only" .-> State
```

## Repository Layout

```text
.
├── .env.example                 # Non-secret config template (secrets live in OCI Vault)
├── CLAUDE.md                    # Guidance and invariants for AI coding agents
├── Makefile                     # Single entrypoint for Terraform, Vault, deploy, verify, backup
├── cloud-init/
│   └── cloud-init.yaml          # First-boot VM bootstrap (swap, Docker, dev tools, Tailscale, OCI SDK)
├── docs/
│   ├── manual-setup.md          # One-time setup (Tailscale signup, OAuth client, OCI Vault secrets)
│   ├── client-setup.md          # macOS & Android LiveSync 1.0 UI + E2EE + event-only sync
│   ├── runbook.md               # Deploy, upgrade, backup, restore, rotation, troubleshooting
│   └── adr/                     # Short Architecture Decision Records (0001–0005)
├── scripts/
│   ├── bootstrap-tfstate.sh     # Create private versioned OCI tfstate bucket + backend.hcl
│   ├── lib-secrets.sh           # Shared OCI Vault read/write helper library
│   ├── secrets-set.sh           # Interactive hidden-input writer for OCI Vault secrets
│   ├── secrets-status.sh        # Show OCI Vault secret status/versions (or print CouchDB pw)
│   ├── tailscale-acl-inspect.sh # Print current tailnet ACL without modifying it
│   ├── provision-tailscale.sh   # Idempotent Tailscale install + Tailscale Serve setup
│   ├── deploy-obsidian-sync.sh  # Deploy CouchDB 3.5 + Instance Principal + Tailscale Serve
│   ├── verify-sync.sh           # tmpfs env, loopback, auth, CORS, isolation, tailnet HTTPS checks
│   ├── backup.sh                # CouchDB snapshot + MacBook plain-Markdown vault archive
│   ├── restore.sh               # Restores CouchDB data and/or plain-Markdown vault safely
│   └── provision-*.sh           # Existing Kiro Crew, Neovim, and GitHub CLI scripts
├── services/obsidian-sync/
│   ├── docker-compose.yml       # couchdb:3.5 bound to 127.0.0.1:5984 (env_file on tmpfs)
│   ├── init-couchdb.sh          # Idempotent single-node init, CORS, and DB creation
│   ├── oci-fetch-secret.py      # Fetches CouchDB password via VM Instance Principal
│   ├── render-runtime-env.sh    # Writes /run/obsidian-sync/couchdb.env on tmpfs (0600)
│   ├── obsidian-sync.service    # systemd unit to fetch secret and start Compose on boot
│   └── etc/local.d/livesync.ini # LiveSync-tuned CouchDB configuration
└── terraform/
    ├── backend.hcl.example      # Template for generated terraform/backend.hcl
    ├── oci/                     # VCN, zero-trust SL, A1 VM, Reserved IP, $1 budget, Vault & IAM
    └── tailscale/               # MagicDNS, tagged node auth key (tag:personal-prod), opt-in ACL
```

## Quickstart

1. **Secrets & Tailscale OAuth**: Follow [docs/manual-setup.md](docs/manual-setup.md) (`make secrets-set` stores Tailscale OAuth creds & CouchDB password in Always Free OCI Vault — zero secrets in `.env`).
2. **Apply & deploy**:
   ```bash
   make tailscale-plan && make tailscale-apply
   make deploy
   make verify
   ```
3. **Clients**: Configure macOS & Android via [docs/client-setup.md](docs/client-setup.md) (`https://obsidian-sync.<your-tailnet>.ts.net`, password via `make couchdb-password`).
4. **Backups**: Set `OBSIDIAN_VAULT_PATH` in `.env`, then run `make backup`.

## Current Status

- [x] Split Terraform stacks (`terraform/oci`, `terraform/tailscale`) with native OCI remote state (`oci-infra-tfstate`).
- [x] `arm-dev-vm` preserved in place (`lifecycle.ignore_changes` guards `user_data` and `source_id`).
- [x] Always Free OCI Vault + `SOFTWARE` key + Dynamic Resource Group (`arm-dev-vm-dg`) + scoped IAM policy provisioned.
- [x] `couchdb:3.5` deployed on `127.0.0.1:5984`, RAM-backed `/run/obsidian-sync/couchdb.env` via Instance Principal (no `.env` on VM disk).
- [x] Backup and restore tested end-to-end with a throwaway vault.
- [x] `arm-dev-vm` joined tailnet as `obsidian-sync` (`tag:personal-prod`); live `https://obsidian-sync.<your-tailnet>.ts.net` TLS, auth (`401`/`200`), CORS, and public-internet isolation verified via `verify-sync.sh --strict-tailnet`.
- [x] Obsidian Self-hosted LiveSync client configured and working.

## Always Free Footprint & Risks

- **Compute**: `VM.Standard.A1.Flex` — 2 OCPU / 12 GB RAM / 100 GB boot volume (within Always Free 4 OCPU / 24 GB / 200 GB).
- **Object Storage**: 1 private, versioned bucket (`oci-infra-tfstate`, well within 20 GB Always Free).
- **OCI Vault**: `DEFAULT` virtual vault + `SOFTWARE` AES-256 key (free up to 150 secrets).
- **OCI idle reclamation**: Oracle may reclaim **Free-tier** Always Free instances with low CPU/network/RAM utilization over 7 days. PAYG accounts are generally exempt, and a `$1/month` budget guardrail (`terraform/oci/budget.tf`) is enabled. Keep local `make backup` copies regularly.

## Docs

- [Manual Setup Checklist](docs/manual-setup.md) · [Client Setup](docs/client-setup.md) · [Operations Runbook](docs/runbook.md)
- ADRs: [0001 LiveSync + Event Sync](docs/adr/0001-livesync-couchdb-event-sync.md) · [0002 Tailscale Serve](docs/adr/0002-tailscale-serve-loopback-couchdb.md) · [0003 Split Terraform + OCI Backend](docs/adr/0003-split-terraform-native-oci-backend.md) · [0004 Dual-Layer Backups](docs/adr/0004-dual-layer-backups.md) · [0005 OCI Vault + Instance Principal](docs/adr/0005-oci-vault-instance-principal-secrets.md)

## Existing VM Dev Tooling

The VM also hosts Kiro Crew (`make kirocrew` / `make kirocrew-reinstall`), Neovim + LazyVim (`make nvim`), and GitHub CLI (`make github`) over the same `oci-arm` SSH alias (`SSH_HOST`). All application ports remain loopback-only with only TCP/22 open to `allowed_ssh_cidr`.
