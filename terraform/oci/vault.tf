# Always Free OCI Vault (DEFAULT virtual vault + SOFTWARE AES-256 master key)
# for centralized secret storage. Secret values themselves are populated out-of-band
# via `make secrets-set` (OCI CLI) so plaintext secrets never enter Terraform state.
locals {
  secret_policy_scope = var.compartment_ocid == var.tenancy_ocid ? "in tenancy" : "in compartment id ${var.compartment_ocid}"
}

resource "oci_kms_vault" "secrets" {
  compartment_id = var.compartment_ocid
  display_name   = "${var.project_name}-vault"
  vault_type     = "DEFAULT"
  freeform_tags  = local.common_tags
}

resource "oci_kms_key" "secrets_master" {
  compartment_id      = var.compartment_ocid
  display_name        = "${var.project_name}-secrets-key"
  management_endpoint = oci_kms_vault.secrets.management_endpoint
  protection_mode     = "SOFTWARE"

  key_shape {
    algorithm = "AES"
    length    = 32
  }

  freeform_tags = local.common_tags
}

# Identity Domains Default domain lookup for creating an Instance Principal dynamic group
data "oci_identity_domains" "default" {
  compartment_id = var.tenancy_ocid
  type           = "DEFAULT"
}

resource "oci_identity_domains_dynamic_resource_group" "vm" {
  idcs_endpoint = data.oci_identity_domains.default.domains[0].url
  display_name  = "${var.project_name}-vm-dg"
  description   = "Instance Principal group matching only ${var.instance_display_name}"
  matching_rule = "ALL { instance.id = '${module.compute_instance.instance_id}' }"
  schemas       = ["urn:ietf:params:scim:schemas:oracle:idcs:DynamicResourceGroup"]
}

# Scoped read-only IAM policy: the VM can read ONLY the CouchDB secret bundle
# (never Tailscale OAuth credentials or any other secret in the vault).
resource "oci_identity_policy" "vm_couchdb_secret" {
  compartment_id = var.tenancy_ocid
  name           = "${var.project_name}-vm-secret-read"
  description    = "Allow ${var.instance_display_name} to read only ${var.couchdb_secret_name} from OCI Vault"
  statements = [
    "Allow dynamic-group 'Default'/'${oci_identity_domains_dynamic_resource_group.vm.display_name}' to read secret-bundles ${local.secret_policy_scope} where target.secret.name = '${var.couchdb_secret_name}'",
  ]
  freeform_tags = local.common_tags
}
