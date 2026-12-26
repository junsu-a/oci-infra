module "vcn" {
  source  = "oracle-terraform-modules/vcn/oci"
  version = "~> 4.0"

  compartment_id = var.compartment_ocid
  tenancy_id     = var.tenancy_ocid

  vcn_name      = "${var.project_name}-vcn"
  vcn_dns_label = replace(lower(var.project_name), "/[^a-z0-9]/", "")
  vcn_cidrs     = [var.vcn_cidr]

  create_internet_gateway = true
  create_nat_gateway      = false
  create_service_gateway  = false

  lockdown_default_seclist = true
  freeform_tags            = local.common_tags
}

resource "oci_core_security_list" "public_zero_trust" {
  compartment_id = var.compartment_ocid
  vcn_id         = module.vcn.vcn_id
  display_name   = "${var.project_name}-public-sl"
  freeform_tags  = local.common_tags

  # Allow all outbound traffic (required for apt, Docker Hub, Tailscale, GitHub, etc.)
  egress_security_rules {
    description = "Allow all outbound traffic"
    destination = "0.0.0.0/0"
    protocol    = "all"
    stateless   = false
  }

  # Strict inbound: SSH (TCP/22) only from allowed_ssh_cidr
  ingress_security_rules {
    description = "Allow SSH only from configured admin CIDR"
    protocol    = "6" # TCP
    source      = var.allowed_ssh_cidr
    stateless   = false

    tcp_options {
      min = 22
      max = 22
    }
  }
}

resource "oci_core_subnet" "public" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = module.vcn.vcn_id
  cidr_block                 = var.public_subnet_cidr
  display_name               = "${var.project_name}-public-subnet"
  dns_label                  = "public"
  route_table_id             = module.vcn.ig_route_id
  security_list_ids          = [oci_core_security_list.public_zero_trust.id]
  prohibit_public_ip_on_vnic = false
  freeform_tags              = local.common_tags
}
