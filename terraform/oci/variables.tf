variable "oci_config_profile" {
  description = "Profile name in ~/.oci/config to use for OCI authentication."
  type        = string
  default     = "DEFAULT"
}

variable "tenancy_ocid" {
  description = "OCID of the OCI tenancy."
  type        = string
}

variable "compartment_ocid" {
  description = "OCID of the OCI compartment where resources will be provisioned (can be the tenancy OCID for root compartment)."
  type        = string
}

variable "project_name" {
  description = "Short name prefix used for naming and tagging OCI resources."
  type        = string
  default     = "arm-dev"
}

variable "vcn_cidr" {
  description = "IPv4 CIDR block for the VCN."
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "IPv4 CIDR block for the public subnet inside the VCN."
  type        = string
  default     = "10.0.1.0/24"
}

variable "allowed_ssh_cidr" {
  description = "CIDR block allowed to connect via SSH (port 22). Must be a restricted IP/CIDR (never 0.0.0.0/0)."
  type        = string
  default     = "203.0.113.10/32"

  validation {
    condition     = var.allowed_ssh_cidr != "0.0.0.0/0" && can(cidrhost(var.allowed_ssh_cidr, 0))
    error_message = "allowed_ssh_cidr must be a valid IPv4 CIDR block and must never be 0.0.0.0/0."
  }
}

variable "ssh_public_key_path" {
  description = "Path to the local SSH public key file to authorize on the VM (e.g., ~/.ssh/id_ed25519.pub)."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "instance_display_name" {
  description = "Display name for the Ampere A1 compute instance."
  type        = string
  default     = "arm-dev-vm"
}

variable "availability_domain_index" {
  description = "Zero-based index of the Availability Domain to use (0, 1, or 2). Increment if Free Tier hits 'Out of host capacity'."
  type        = number
  default     = 0

  validation {
    condition     = var.availability_domain_index >= 0 && floor(var.availability_domain_index) == var.availability_domain_index
    error_message = "availability_domain_index must be a non-negative integer (e.g., 0, 1, or 2)."
  }
}

variable "ocpus" {
  description = "Number of OCPUs for the VM.Standard.A1.Flex instance (free monthly allowance: 4 OCPUs / 3,000 OCPU-hrs on PAYG; 2 OCPUs / 1,500 OCPU-hrs on unpaid Free Tier)."
  type        = number
  default     = 4

  validation {
    condition     = var.ocpus >= 1
    error_message = "ocpus must be at least 1."
  }
}

variable "memory_in_gbs" {
  description = "Memory in GBs for the VM.Standard.A1.Flex instance (free monthly allowance: 24 GB / 18,000 GB-hrs on PAYG; 12 GB / 9,000 GB-hrs on unpaid Free Tier)."
  type        = number
  default     = 24

  validation {
    condition     = var.memory_in_gbs >= 1
    error_message = "memory_in_gbs must be at least 1."
  }
}

variable "boot_volume_size_in_gbs" {
  description = "Boot volume size in GBs (minimum 50 GB; Always Free total block/boot storage limit: 200 GB)."
  type        = number
  default     = 100

  validation {
    condition     = var.boot_volume_size_in_gbs >= 50
    error_message = "boot_volume_size_in_gbs must be at least 50 GB."
  }
}

variable "freeform_tags" {
  description = "Additional freeform tags applied to all provisioned resources."
  type        = map(string)
  default     = {}
}

variable "monthly_budget_amount" {
  description = "Monthly tenancy-wide budget threshold in USD for PAYG cost guardrails."
  type        = number
  default     = 1

  validation {
    condition     = var.monthly_budget_amount >= 1
    error_message = "monthly_budget_amount must be at least 1."
  }
}

variable "budget_alert_email" {
  description = "Email address(es) to notify when actual or forecasted spend hits monthly_budget_amount. Leave empty to skip budget creation."
  type        = string
  default     = ""
}

variable "couchdb_secret_name" {
  description = "Name of the OCI Vault secret storing the CouchDB admin password fetched by the VM via Instance Principal."
  type        = string
  default     = "obsidian-couchdb-password"
}
