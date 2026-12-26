output "vcn_id" {
  description = "OCID of the provisioned VCN."
  value       = module.vcn.vcn_id
}

output "public_subnet_id" {
  description = "OCID of the public subnet."
  value       = oci_core_subnet.public.id
}

output "availability_domain" {
  description = "Availability Domain selected for the compute instance."
  value       = module.compute_instance.availability_domain
}

output "image_id" {
  description = "OCID of the Canonical Ubuntu 24.04 Minimal aarch64 image used."
  value       = local.ubuntu_image.id
}

output "image_display_name" {
  description = "Display name of the Canonical Ubuntu 24.04 Minimal aarch64 image used."
  value       = local.ubuntu_image.display_name
}

output "instance_id" {
  description = "OCID of the Ampere A1 compute instance."
  value       = module.compute_instance.instance_id
}

output "reserved_public_ip_id" {
  description = "OCID of the Reserved Public IP attached to the compute instance."
  value       = oci_core_public_ip.reserved.id
}

output "instance_public_ip" {
  description = "Reserved Public IPv4 address attached to the compute instance."
  value       = oci_core_public_ip.reserved.ip_address
}

output "instance_private_ip" {
  description = "Private IPv4 address of the compute instance."
  value       = module.compute_instance.private_ip
}

output "ssh_command" {
  description = "SSH command to connect to the instance."
  value       = "ssh ubuntu@${oci_core_public_ip.reserved.ip_address}"
}

output "monthly_budget_id" {
  description = "OCID of the tenancy-wide monthly budget guardrail (if enabled)."
  value       = try(oci_budget_budget.monthly_guardrail[0].id, null)
}
