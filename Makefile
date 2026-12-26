TF_DIR := terraform

.PHONY: help init plan apply destroy fmt validate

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
