locals {
  name                 = "${var.project_name}-${var.environment}"
  public_fqdn          = "${var.record_name}.${var.public_subdomain}.${var.parent_domain}"
  counting_fqdn        = "${var.counting_record_name}.${var.private_zone_name}"
  counting_service_url = "http://${local.counting_fqdn}:${var.counting_app_port}"

  counting_least_privilege_egress = {
    https = {
      description = "HTTPS egress for bootstrap, package repos, and SSM"
      ip_protocol = "tcp"
      from_port   = 443
      to_port     = 443
      cidr_ipv4   = "0.0.0.0/0"
    }
  }

  common_tags = merge(
    {
      Project     = var.project_name
      Environment = var.environment
      Scenario    = "geolocation-routing"
      ManagedBy   = "Terraform"
    },
    var.tags,
  )
}

module "iam_ssm" {
  source = "../../modules/iam-ssm"

  name_prefix = local.name
}

#------------------------------------------------------------------------------
# Primary Region: Dashboard + Shared Counting + Primary TGW
#------------------------------------------------------------------------------
module "dashboard_primary" {
  source = "../../modules/dashboard-stack"

  name                       = "${local.name}-reg1"
  vpc_cidr                   = var.primary_vpc_cidr
  public_subnet_cidrs        = var.primary_public_subnet_cidrs
  private_subnet_cidrs       = var.primary_private_subnet_cidrs
  nlb_allowed_ingress_cidrs  = var.nlb_allowed_ingress_cidrs
  strict_sg_references       = true
  upstream_cidrs             = var.counting_private_subnet_cidrs
  upstream_port              = var.counting_app_port
  app_port                   = var.dashboard_app_port
  app_download_url           = var.dashboard_app_download_url
  app_environment            = { COUNTING_SERVICE_URL = local.counting_service_url }
  use_region_info_page       = var.use_region_info_page
  region_label               = var.primary_region_label
  instance_type              = var.instance_type
  root_volume_size           = var.root_volume_size
  iam_instance_profile_name  = module.iam_ssm.instance_profile_name
  key_name                   = var.key_name
  enable_deletion_protection = var.enable_deletion_protection
}

module "counting" {
  source = "../../modules/counting-stack"

  name                       = "${local.name}-cnt"
  vpc_cidr                   = var.counting_vpc_cidr
  private_subnet_cidrs       = var.counting_private_subnet_cidrs
  allowed_ingress_cidrs      = concat(var.primary_private_subnet_cidrs, var.secondary_private_subnet_cidrs)
  strict_sg_references       = true
  allow_all_egress           = false
  custom_egress_rules        = local.counting_least_privilege_egress
  app_port                   = var.counting_app_port
  app_download_url           = var.counting_app_download_url
  instance_type              = var.instance_type
  root_volume_size           = var.root_volume_size
  iam_instance_profile_name  = module.iam_ssm.instance_profile_name
  key_name                   = var.key_name
  enable_deletion_protection = var.enable_deletion_protection
}

module "tgw_primary" {
  source = "../../modules/transit-gateway"

  name            = local.name
  description     = "${local.name} primary TGW (${var.aws_region})"
  amazon_side_asn = var.tgw_amazon_side_asn

  vpc_attachments = {
    dashboard_primary = {
      vpc_id     = module.dashboard_primary.vpc_id
      subnet_ids = module.dashboard_primary.private_subnet_ids
      vpc_route_tables = {
        public  = module.dashboard_primary.public_route_table_id
        private = module.dashboard_primary.private_route_table_id
      }
      # Public RT needs 10.30 return route from Dashboard NAT back through TGW.
      vpc_route_cidrs = [var.counting_vpc_cidr]
    }
    counting = {
      vpc_id     = module.counting.vpc_id
      subnet_ids = module.counting.private_subnet_ids
      vpc_route_tables = {
        private = module.counting.private_route_table_id
      }
      vpc_route_cidrs = [var.primary_vpc_cidr, var.secondary_vpc_cidr, "0.0.0.0/0"]
    }
  }

  static_routes = {
    to_dashboard_primary = {
      destination_cidr_block = var.primary_vpc_cidr
      attachment_key         = "dashboard_primary"
    }
    to_counting = {
      destination_cidr_block = var.counting_vpc_cidr
      attachment_key         = "counting"
    }
    default_egress = {
      destination_cidr_block = "0.0.0.0/0"
      attachment_key         = "dashboard_primary"
    }
  }
}

#------------------------------------------------------------------------------
# Secondary Region: Dashboard + Secondary TGW + Inter-Region TGW Peering
#------------------------------------------------------------------------------
module "dashboard_secondary" {
  source = "../../modules/dashboard-stack"
  providers = {
    aws = aws.secondary
  }

  name                       = "${local.name}-reg2"
  vpc_cidr                   = var.secondary_vpc_cidr
  public_subnet_cidrs        = var.secondary_public_subnet_cidrs
  private_subnet_cidrs       = var.secondary_private_subnet_cidrs
  nlb_allowed_ingress_cidrs  = var.nlb_allowed_ingress_cidrs
  strict_sg_references       = true
  upstream_cidrs             = var.counting_private_subnet_cidrs
  upstream_port              = var.counting_app_port
  app_port                   = var.dashboard_app_port
  app_download_url           = var.dashboard_app_download_url
  app_environment            = { COUNTING_SERVICE_URL = local.counting_service_url }
  use_region_info_page       = var.use_region_info_page
  region_label               = var.secondary_region_label
  instance_type              = var.instance_type
  root_volume_size           = var.root_volume_size
  iam_instance_profile_name  = module.iam_ssm.instance_profile_name
  key_name                   = var.key_name
  enable_deletion_protection = var.enable_deletion_protection
}

module "tgw_secondary" {
  source = "../../modules/transit-gateway"
  providers = {
    aws = aws.secondary
  }

  name            = "${local.name}-sec"
  description     = "${local.name} secondary TGW (${var.secondary_aws_region})"
  amazon_side_asn = var.secondary_tgw_amazon_side_asn

  vpc_attachments = {
    dashboard_secondary = {
      vpc_id     = module.dashboard_secondary.vpc_id
      subnet_ids = module.dashboard_secondary.private_subnet_ids
      vpc_route_tables = {
        private = module.dashboard_secondary.private_route_table_id
      }
      # Keeps 0.0.0.0/0 on Secondary Dashboard's own NAT GW; routes Counting 10.30 via TGW peering.
      vpc_route_cidrs = [var.counting_vpc_cidr]
    }
  }

  static_routes = {
    to_dashboard_secondary = {
      destination_cidr_block = var.secondary_vpc_cidr
      attachment_key         = "dashboard_secondary"
    }
  }
}

module "tgw_peering" {
  source = "../../modules/tgw-peering"
  providers = {
    aws.primary   = aws
    aws.secondary = aws.secondary
  }

  name                         = local.name
  primary_region               = var.aws_region
  secondary_region             = var.secondary_aws_region
  primary_tgw_id               = module.tgw_primary.tgw_id
  secondary_tgw_id             = module.tgw_secondary.tgw_id
  primary_tgw_route_table_id   = module.tgw_primary.route_table_id
  secondary_tgw_route_table_id = module.tgw_secondary.route_table_id
  primary_peering_cidrs        = [var.secondary_vpc_cidr]
  secondary_peering_cidrs      = [var.counting_vpc_cidr]
}

#------------------------------------------------------------------------------
# Public Route 53 Zone + Automated Cloudflare NS Delegation
#------------------------------------------------------------------------------
module "public_dns" {
  source = "../../modules/public-dns"

  name                         = local.name
  parent_domain                = var.parent_domain
  public_subdomain             = var.public_subdomain
  enable_cloudflare_delegation = var.enable_cloudflare_delegation
  cloudflare_zone_id           = var.cloudflare_zone_id
  ns_ttl                       = var.ns_ttl
  tags                         = local.common_tags
}
