OCI_TF_DIR := terraform/oci
TS_TF_DIR  := terraform/tailscale

SSH_HOST ?= oci-arm

# Load non-secret config + Tailscale OAuth secrets from OCI Vault into subshell memory only
LOAD_TS_ENV = . ./scripts/lib-secrets.sh && load_tailscale_secrets

.PHONY: help bootstrap-state fmt validate \
        secrets-set secrets-status couchdb-password \
        init plan apply destroy \
        oci-init oci-plan oci-apply oci-destroy \
        tailscale-init tailscale-acl-show tailscale-plan tailscale-apply tailscale-vm \
        deploy verify backup restore logs upgrade-couchdb \
        kirocrew kirocrew-reinstall nvim github

help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-20s %s\n", $$1, $$2}'

## State & Quality
bootstrap-state: ## Create private versioned OCI tfstate bucket and terraform/backend.hcl
	./scripts/bootstrap-tfstate.sh

fmt: ## Recursively format all Terraform files
	terraform fmt -recursive

validate: ## Validate both OCI and Tailscale Terraform configurations
	terraform -chdir=$(OCI_TF_DIR) validate
	terraform -chdir=$(TS_TF_DIR) validate

## Secrets (Always Free OCI Vault)
secrets-set: ## Interactively store or rotate secrets in OCI Vault (hidden input)
	./scripts/secrets-set.sh

secrets-status: ## Show OCI Vault secret status and version numbers (no values printed)
	./scripts/secrets-status.sh

couchdb-password: ## Print obsidian-couchdb-password from OCI Vault for Obsidian client setup
	./scripts/secrets-status.sh --print-couchdb-password

## OCI Terraform (terraform/oci)
oci-init: ## Initialize OCI Terraform stack with native OCI backend
	terraform -chdir=$(OCI_TF_DIR) init -backend-config=../backend.hcl

oci-plan: ## Preview OCI infrastructure changes
	terraform -chdir=$(OCI_TF_DIR) plan

oci-apply: ## Provision or update OCI infrastructure
	terraform -chdir=$(OCI_TF_DIR) apply

oci-destroy: ## Destroy OCI infrastructure (confirm carefully!)
	terraform -chdir=$(OCI_TF_DIR) destroy

# Backwards-compatible aliases
init: oci-init
plan: oci-plan
apply: oci-apply
destroy: oci-destroy

## Tailscale Terraform (terraform/tailscale)
tailscale-init: ## Initialize Tailscale Terraform stack with native OCI backend
	terraform -chdir=$(TS_TF_DIR) init -backend-config=../backend.hcl

tailscale-acl-show: ## Print current tailnet ACL without modifying it (uses OCI Vault creds)
	./scripts/tailscale-acl-inspect.sh

tailscale-plan: ## Preview Tailscale changes (loads OAuth creds from OCI Vault)
	@$(LOAD_TS_ENV) && terraform -chdir=$(TS_TF_DIR) plan

tailscale-apply: ## Apply Tailscale changes (loads OAuth creds from OCI Vault)
	@$(LOAD_TS_ENV) && terraform -chdir=$(TS_TF_DIR) apply

tailscale-vm: ## Install/join Tailscale and configure Tailscale Serve on the VM
	@. ./scripts/lib-secrets.sh && _resolve_oci_vault_context && \
	AUTH_KEY="$${TAILSCALE_AUTH_KEY:-$$(terraform -chdir=$(TS_TF_DIR) output -raw tailnet_auth_key 2>/dev/null || true)}"; \
	{ printf 'export TAILSCALE_HOSTNAME=%q\n' "$${TAILSCALE_HOSTNAME:-obsidian-sync}"; \
	  printf 'export TAILSCALE_AUTH_KEY=%q\n' "$$AUTH_KEY"; \
	  cat scripts/provision-tailscale.sh; } | ssh $(SSH_HOST) 'bash -s'

## Obsidian Sync Service (CouchDB 3.5 + Tailscale Serve)
deploy: ## Deploy/update CouchDB 3.5 (Instance Principal secrets) and Tailscale Serve
	./scripts/deploy-obsidian-sync.sh

verify: ## Verify tmpfs env, loopback bind, auth, CORS, public isolation, and tailnet HTTPS
	./scripts/verify-sync.sh

logs: ## Tail CouchDB container logs on the VM
	ssh $(SSH_HOST) 'cd /opt/apps/obsidian-sync && docker compose logs -f --tail=100 couchdb'

upgrade-couchdb: ## Pull latest image matching docker-compose.yml tag, restart, and verify
	ssh $(SSH_HOST) 'cd /opt/apps/obsidian-sync && docker compose pull couchdb && docker compose up -d couchdb'
	./scripts/verify-sync.sh

backup: ## Back up CouchDB snapshot + MacBook plain-Markdown vault (PRUNE=1 optional)
	./scripts/backup.sh $(if $(VAULT_PATH),--vault-path "$(VAULT_PATH)",) $(if $(PRUNE),--prune,)

restore: ## Restore backup (requires BACKUP_DIR=<path> and TARGET_VAULT=<path>)
	@if [ -z "$(BACKUP_DIR)" ]; then echo "Usage: make restore BACKUP_DIR=backups/<timestamp> TARGET_VAULT=/path/to/new-vault"; exit 1; fi
	./scripts/restore.sh --backup-dir "$(BACKUP_DIR)" $(if $(TARGET_VAULT),--target-vault "$(TARGET_VAULT)",--couchdb-only) --yes

## Existing VM Dev Tooling
kirocrew: ## Install/repair the Kiro Crew gateway on the VM over SSH
	ssh $(SSH_HOST) 'bash -s' < scripts/provision-kirocrew.sh

kirocrew-reinstall: ## Re-run the kirocrew CLI installer on the VM, then repair the service
	ssh $(SSH_HOST) 'KIROCREW_REINSTALL=1 bash -s' < scripts/provision-kirocrew.sh

nvim: ## Install/update Neovim, dependencies, and junsu-a/nvim config on the VM over SSH
	ssh $(SSH_HOST) 'bash -s' < scripts/provision-nvim.sh

github: ## Install gh CLI, sync local Git identity, and generate a dedicated VM SSH key
	ssh $(SSH_HOST) "GIT_USER_NAME='$$(git config --global user.name)' GIT_USER_EMAIL='$$(git config --global user.email)' bash -s" < scripts/provision-github.sh
