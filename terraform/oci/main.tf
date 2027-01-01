locals {
  common_tags = merge(
    {
      ManagedBy = "Terraform"
      Project   = var.project_name
    },
    var.freeform_tags
  )

  # Resolve the Availability Domain by index
  ad_count            = length(data.oci_identity_availability_domains.ads.availability_domains)
  selected_ad_index   = var.availability_domain_index % local.ad_count
  availability_domain = data.oci_identity_availability_domains.ads.availability_domains[local.selected_ad_index].name

  # Latest Canonical Ubuntu 24.04 Minimal aarch64 image
  ubuntu_image = data.oci_core_images.ubuntu_2404_minimal_aarch64.images[0]

  # Cloud-init bootstrap script (base64-encoded)
  cloud_init_user_data = filebase64("${path.module}/../../cloud-init/cloud-init.yaml")
}

data "oci_identity_availability_domains" "ads" {
  compartment_id = var.tenancy_ocid
}

data "oci_core_images" "ubuntu_2404_minimal_aarch64" {
  compartment_id           = var.compartment_ocid
  operating_system         = "Canonical Ubuntu"
  operating_system_version = "24.04 Minimal aarch64"
  shape                    = "VM.Standard.A1.Flex"
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"

  filter {
    name   = "display_name"
    values = ["^Canonical-Ubuntu-24\\.04-Minimal-aarch64-.*$"]
    regex  = true
  }
}
