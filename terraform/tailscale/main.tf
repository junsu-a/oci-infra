resource "tailscale_dns_preferences" "this" {
  magic_dns = var.enable_magic_dns
}

resource "tailscale_tailnet_key" "oci_vm" {
  reusable      = var.auth_key_reusable
  ephemeral     = false
  preauthorized = true
  expiry        = var.auth_key_expiry_seconds
  description   = "OCI ARM64 VM obsidian-sync"
  tags          = (var.manage_acl || var.use_device_tag) ? [var.device_tag] : []

  depends_on = [tailscale_acl.this]
}
