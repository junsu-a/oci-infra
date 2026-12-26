# oci-infra

Production-grade, modular Terraform repository for provisioning an Always Free-safe **Oracle Cloud Infrastructure (OCI) ARM64 (Ampere A1)** VM running Ubuntu 24.04 Minimal, bootstrapped with Docker, Tailscale, swap, and unattended security upgrades.

## Repository Structure

```text
.
├── Makefile
├── README.md
├── cloud-init/
│   └── cloud-init.yaml          # Swap, Docker, Tailscale, CLI tools, unattended upgrades
└── terraform/
    ├── providers.tf             # OCI provider (~/.oci/config DEFAULT profile)
    ├── variables.tf             # Parameterized sizing, AD index, SSH CIDR validation
    ├── main.tf                  # Data sources (ADs, latest Ubuntu 24.04 Minimal aarch64)
    ├── network.tf               # Official OCI VCN module, strict zero-trust security list, public subnet
    ├── compute.tf               # Ampere A1 Flex instance via local wrapper module
    ├── modules/
    │   └── ampere-instance/     # Clean wrapper for VM.Standard.A1.Flex shapes
    ├── outputs.tf               # Instance IPs, OCIDs, image info, SSH command
    └── terraform.tfvars.example # Example variable values
```

## Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/install) `>= 1.17.0`
- Configured OCI CLI credentials at `~/.oci/config` (`[DEFAULT]` profile)
- An SSH keypair (default: `~/.ssh/id_ed25519.pub`)

## Setup

1. Copy the example variables file:

   ```bash
   cp terraform/terraform.tfvars.example terraform/terraform.tfvars
   ```

2. Edit `terraform/terraform.tfvars` and set:
   - `tenancy_ocid` and `compartment_ocid` (from `~/.oci/config` or the OCI Console)
   - `allowed_ssh_cidr` to your current public IP in `/32` notation (e.g., `$(curl -s ifconfig.me)/32`). `0.0.0.0/0` is rejected by Terraform validation.
   - `ssh_public_key_path` if your key is not at `~/.ssh/id_ed25519.pub`.

## Provisioning

```bash
make init
make validate
make plan
make apply
```

To tear down everything cleanly:

```bash
make destroy
```

## Handling OCI Free Tier `Out of host capacity`

Always Free `VM.Standard.A1.Flex` capacity in popular regions is frequently exhausted. Two strategies work well:

1. **Switch Availability Domains**: Change `availability_domain_index` in `terraform/terraform.tfvars` (`0`, `1`, or `2`) and re-run `make apply`.
2. **Retry loop**: Periodically retry `terraform apply -auto-approve` until capacity opens up (respecting OCI API rate limits):

   ```bash
   until terraform -chdir=terraform apply -auto-approve; do
     echo "Capacity unavailable, retrying in 60s..."
     sleep 60
   done
   ```

## Connecting via SSH & Tailscale

1. **Initial SSH connection** (from your `allowed_ssh_cidr`):

   ```bash
   terraform -chdir=terraform output -raw ssh_command
   # e.g. ssh ubuntu@<public-ip>
   ```

2. **Verify cloud-init bootstrap**:

   ```bash
   cloud-init status --wait
   docker --version && docker compose version
   free -h
   ls -ld /opt/apps
   ```

3. **Bring up Tailscale**:

   ```bash
   sudo tailscale up --ssh
   ```

   Once Tailscale is connected, you can reach the VM over your private tailnet without exposing any application ports publicly. Optionally, you can tighten or remove public SSH access once Tailscale SSH is verified.
