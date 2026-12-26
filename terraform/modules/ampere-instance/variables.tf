variable "compartment_id" {
  description = "OCID of the OCI compartment where the instance will be created."
  type        = string
}

variable "availability_domain" {
  description = "Availability Domain name where the instance will be placed."
  type        = string
}

variable "display_name" {
  description = "Display name of the compute instance."
  type        = string
}

variable "shape" {
  description = "Compute shape name (defaults to Always Free Ampere A1 Flex)."
  type        = string
  default     = "VM.Standard.A1.Flex"
}

variable "ocpus" {
  description = "Number of OCPUs allocated to the flexible shape."
  type        = number
}

variable "memory_in_gbs" {
  description = "Memory in GBs allocated to the flexible shape."
  type        = number
}

variable "image_id" {
  description = "OCID of the OS image used to boot the instance."
  type        = string
}

variable "boot_volume_size_in_gbs" {
  description = "Boot volume size in GBs."
  type        = number
  default     = 100
}

variable "preserve_boot_volume" {
  description = "Whether to preserve the boot volume when the instance is terminated."
  type        = bool
  default     = false
}

variable "instance_state" {
  description = "Desired lifecycle state of the instance (RUNNING or STOPPED)."
  type        = string
  default     = "RUNNING"
}

variable "subnet_id" {
  description = "OCID of the subnet for the primary VNIC."
  type        = string
}

variable "assign_public_ip" {
  description = "Whether to assign an ephemeral public IPv4 address to the primary VNIC."
  type        = bool
  default     = true
}

variable "vnic_display_name" {
  description = "Display name for the primary VNIC."
  type        = string
  default     = null
}

variable "hostname_label" {
  description = "Hostname label for the primary VNIC."
  type        = string
  default     = null
}

variable "nsg_ids" {
  description = "Optional list of Network Security Group OCIDs to attach to the primary VNIC."
  type        = list(string)
  default     = []
}

variable "skip_source_dest_check" {
  description = "Whether to disable source/destination check on the primary VNIC."
  type        = bool
  default     = false
}

variable "ssh_public_key" {
  description = "SSH public key string authorized for the default user."
  type        = string
}

variable "user_data" {
  description = "Optional base64-encoded cloud-init user data."
  type        = string
  default     = null
}

variable "freeform_tags" {
  description = "Freeform tags applied to the instance and its primary VNIC."
  type        = map(string)
  default     = {}
}
