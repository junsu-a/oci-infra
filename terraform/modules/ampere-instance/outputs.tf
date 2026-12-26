output "instance_id" {
  description = "OCID of the compute instance."
  value       = oci_core_instance.this.id
}

output "public_ip" {
  description = "Public IPv4 address of the compute instance."
  value       = oci_core_instance.this.public_ip
}

output "private_ip" {
  description = "Private IPv4 address of the compute instance."
  value       = oci_core_instance.this.private_ip
}

output "availability_domain" {
  description = "Availability Domain of the compute instance."
  value       = oci_core_instance.this.availability_domain
}

output "boot_volume_id" {
  description = "OCID of the instance boot volume."
  value       = oci_core_instance.this.boot_volume_id
}
