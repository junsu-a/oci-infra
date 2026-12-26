# Local wrapper module for flexible Ampere A1 (VM.Standard.A1.Flex) instances.
# The upstream oracle-terraform-modules/compute-instance/oci module sets
# baseline_ocpu_utilization unconditionally, which OCI rejects on Ampere A1 shapes.
module "compute_instance" {
  source = "./modules/ampere-instance"

  compartment_id      = var.compartment_ocid
  availability_domain = local.availability_domain
  display_name        = var.instance_display_name

  shape                   = "VM.Standard.A1.Flex"
  ocpus                   = var.ocpus
  memory_in_gbs           = var.memory_in_gbs
  image_id                = local.ubuntu_image.id
  boot_volume_size_in_gbs = var.boot_volume_size_in_gbs

  subnet_id         = oci_core_subnet.public.id
  assign_public_ip  = false
  vnic_display_name = "${var.project_name}-vnic"
  hostname_label    = replace(lower(var.project_name), "/[^a-z0-9]/", "")
  ssh_public_key    = trimspace(file(pathexpand(var.ssh_public_key_path)))
  user_data         = local.cloud_init_user_data
  freeform_tags     = local.common_tags
}

resource "oci_core_public_ip" "reserved" {
  compartment_id = var.compartment_ocid
  lifetime       = "RESERVED"
  display_name   = "${var.project_name}-reserved-ip"
  private_ip_id  = module.compute_instance.primary_private_ip_id
  freeform_tags  = local.common_tags
}
