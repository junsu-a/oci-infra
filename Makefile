TF_DIR := terraform

SSH_HOST ?= oci-arm

.PHONY: help init plan apply destroy fmt validate kirocrew kirocrew-reinstall nvim github

help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-12s %s\n", $$1, $$2}'

init: ## Initialize Terraform providers and modules
	terraform -chdir=$(TF_DIR) init

plan: ## Preview infrastructure changes
	terraform -chdir=$(TF_DIR) plan

apply: ## Provision or update OCI infrastructure
	terraform -chdir=$(TF_DIR) apply

destroy: ## Destroy all provisioned OCI infrastructure
	terraform -chdir=$(TF_DIR) destroy

fmt: ## Recursively format all Terraform files
	terraform fmt -recursive

validate: ## Validate Terraform configuration syntax and types
	terraform -chdir=$(TF_DIR) validate

kirocrew: ## Install/repair the Kiro Crew gateway on the VM over SSH
	ssh $(SSH_HOST) 'bash -s' < scripts/provision-kirocrew.sh

kirocrew-reinstall: ## Re-run the kirocrew CLI installer on the VM, then repair the service
	ssh $(SSH_HOST) 'KIROCREW_REINSTALL=1 bash -s' < scripts/provision-kirocrew.sh

nvim: ## Install/update Neovim, dependencies, and junsu-a/nvim config on the VM over SSH
	ssh $(SSH_HOST) 'bash -s' < scripts/provision-nvim.sh

github: ## Install gh CLI, sync local Git identity, and generate a dedicated VM SSH key
	ssh $(SSH_HOST) "GIT_USER_NAME='$$(git config --global user.name)' GIT_USER_EMAIL='$$(git config --global user.email)' bash -s" < scripts/provision-github.sh
