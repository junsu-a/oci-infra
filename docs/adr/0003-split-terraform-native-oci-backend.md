# ADR 0003: Split Terraform Stacks with Native `oci` Backend

- **Status**: Accepted

## Context
The repo originally kept a single local-state `terraform/` directory for OCI resources. Adding Tailscale provider management into the same state couples unrelated blast radii and API credentials, while local `tfstate` risks accidental loss or committing sensitive outputs (such as Tailscale auth keys).

## Decision
Split Terraform into two independent stacks:
- `terraform/oci/` (`key = "oci/terraform.tfstate"`)
- `terraform/tailscale/` (`key = "tailscale/terraform.tfstate"`)

Both store remote state in a single private, versioned OCI Object Storage bucket (`oci-infra-tfstate`, Always Free tier up to 20 GB) using Terraform's native `backend "oci"` (no S3-compat credentials needed). Guard `oci_core_instance.this` with `lifecycle.ignore_changes` on `user_data` and `source_id`, and keep Tailscale ACL management opt-in (`manage_acl = false`).

## Consequences
- Changes to Tailscale auth keys/DNS never risk touching OCI compute or networking.
- Auth keys and state live off-disk in a versioned, private bucket.
- Single-AD `us-sanjose-1` A1 instances are protected against accidental replacement during routine `terraform apply`.
