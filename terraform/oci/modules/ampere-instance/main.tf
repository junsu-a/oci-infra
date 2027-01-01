resource "oci_core_instance" "this" {
  availability_domain  = var.availability_domain
  compartment_id       = var.compartment_id
  display_name         = var.display_name
  shape                = var.shape
  preserve_boot_volume = var.preserve_boot_volume
  state                = var.instance_state

  shape_config {
    ocpus         = var.ocpus
    memory_in_gbs = var.memory_in_gbs
  }

  source_details {
    source_type             = "image"
    source_id               = var.image_id
    boot_volume_size_in_gbs = var.boot_volume_size_in_gbs
  }

  create_vnic_details {
    subnet_id              = var.subnet_id
    assign_public_ip       = var.assign_public_ip
    display_name           = var.vnic_display_name
    hostname_label         = var.hostname_label
    nsg_ids                = var.nsg_ids
    skip_source_dest_check = var.skip_source_dest_check
    freeform_tags          = var.freeform_tags
  }

  metadata = merge(
    {
      ssh_authorized_keys = var.ssh_public_key
    },
    var.user_data != null ? { user_data = var.user_data } : {}
  )

  freeform_tags = var.freeform_tags

  # Guard against accidental VM destruction/recreation when cloud-init.yaml is
  # edited or Canonical publishes a newer Ubuntu image. Use `terraform apply
  # -replace=...` explicitly when rebuilding the VM from scratch.
  lifecycle {
    ignore_changes = [
      metadata["user_data"],
      source_details[0].source_id,
    ]
  }
}

data "oci_core_vnic_attachments" "this" {
  compartment_id = var.compartment_id
  instance_id    = oci_core_instance.this.id
}

data "oci_core_private_ips" "this" {
  vnic_id = data.oci_core_vnic_attachments.this.vnic_attachments[0].vnic_id
}
