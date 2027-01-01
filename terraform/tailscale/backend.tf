terraform {
  backend "oci" {
    key = "tailscale/terraform.tfstate"
  }
}
