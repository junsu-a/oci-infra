# oci-infra

Production-grade, modular Terraform repository for provisioning an Always Free-safe **Oracle Cloud Infrastructure (OCI) ARM64 (Ampere A1)** VM running Ubuntu 24.04 Minimal, bootstrapped with Docker, swap, and unattended security upgrades.

## Repository Structure

```text
.
├── Makefile
├── README.md
├── cloud-init/
│   └── cloud-init.yaml          # Swap, Docker, CLI tools, Kiro Crew, unattended upgrades
├── scripts/
│   └── provision-kirocrew.sh   # Idempotent Kiro Crew gateway setup, run on the VM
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

## Connecting via SSH

1. **Connect via SSH** (from your `allowed_ssh_cidr`):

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

3. **Access private services via SSH tunneling** (no application ports are exposed publicly):

   ```bash
   ssh -L 8080:127.0.0.1:8080 ubuntu@<public-ip>
   ```

4. **Connect from Antigravity Desktop App (persistent background workflows):**

   Add your Reserved Public IP to `~/.ssh/config`:

   ```sshconfig
   Host oci-arm
     HostName <public-ip>
     User ubuntu
     IdentityFile ~/.ssh/id_ed25519
     IdentitiesOnly yes
     ServerAliveInterval 60
     ServerAliveCountMax 3
   ```

   Then in the Antigravity Desktop App, press `Cmd + Shift + P` → **Connect to SSH Host…** → select `oci-arm`. Agents and terminals will run natively on the VM and continue running even when your laptop sleeps.

## Kiro Crew remote gateway

The VM runs its own Kiro Crew gateway as the `kirocrew` systemd unit: loopback
only on port `5476`, started at boot, restarted on crash. The unit install also
adds the AppArmor profile Ubuntu 24.04 needs for unprivileged user namespaces
(without it, agents cannot run on the VM).

- **First boot**: `cloud-init/cloud-init.yaml` installs the CLI and the service
  (step 5 of `runcmd`).
- **Later repairs/updates**: from the repo root, run `make kirocrew`. It pipes
  `scripts/provision-kirocrew.sh` to the VM over the `oci-arm` SSH alias and only
  acts on what is missing. `make kirocrew-reinstall` forces the CLI installer to
  run again (use it to pick up a new Kiro Crew release). Override the alias with
  `make kirocrew SSH_HOST=<alias>`.
- **Hub side (your Mac)**: add the VM in **Settings → Remote Crew** of your local
  Kiro Crew dashboard. SSH transport, host alias `oci-arm`, remote port `5476`,
  remote binary `/home/ubuntu/.local/bin/kirocrew`. Only TCP/22 needs to be open;
  no other firewall change is required.

Sign-in for the VM's own dashboard happens inside the embedded crew pane, or with
`kirocrew token` run on the VM.
