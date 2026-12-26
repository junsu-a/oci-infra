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

output "instance_public_ip" {
  description = "Public IPv4 address of the compute instance."
  value       = module.compute_instance.public_ip
}

output "instance_private_ip" {
  description = "Private IPv4 address of the compute instance."
  value       = module.compute_instance.private_ip
}

output "ssh_command" {
  description = "SSH command to connect to the instance."
  value       = "ssh ubuntu@${module.compute_instance.public_ip}"
}
