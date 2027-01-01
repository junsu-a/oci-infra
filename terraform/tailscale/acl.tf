# Opt-in tailnet policy management.
# Disabled by default (manage_acl = false) so Terraform never overwrites an
# existing tailnet ACL unexpectedly. Run `make tailscale-acl-show` first,
# merge any existing rules into policy.hujson, and then set manage_acl = true.
resource "tailscale_acl" "this" {
  count = var.manage_acl ? 1 : 0

  acl                        = file("${path.module}/policy.hujson")
  overwrite_existing_content = true
}
