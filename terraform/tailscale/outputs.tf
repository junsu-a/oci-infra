output "tailnet_auth_key" {
  description = "Preauthorized auth key for joining the OCI VM to the tailnet (sensitive)."
  value       = tailscale_tailnet_key.oci_vm.key
  sensitive   = true
}

output "device_tag" {
  description = "Device tag configured for the OCI VM auth key (if enabled)."
  value       = (var.manage_acl || var.use_device_tag) ? var.device_tag : null
}

output "acl_managed" {
  description = "Whether Terraform is currently managing the tailnet ACL policy file."
  value       = var.manage_acl
}
