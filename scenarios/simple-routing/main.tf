locals {
  name = "${var.project_name}-${var.environment}"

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
      Scenario    = "simple-routing"
      ManagedBy   = "Terraform"
    },
    var.tags,
  )
}

module "iam_ssm" {
  source = "../../modules/iam-ssm"

  name_prefix = local.name
}

module "dashboard" {
  source = "../../modules/dashboard-stack"

  name                       = local.name
  vpc_cidr                   = var.dashboard_vpc_cidr
  public_subnet_cidrs        = var.dashboard_public_subnet_cidrs
  private_subnet_cidrs       = var.dashboard_private_subnet_cidrs
  nlb_allowed_ingress_cidrs  = var.nlb_allowed_ingress_cidrs
  strict_sg_references       = true
  upstream_cidrs             = var.counting_private_subnet_cidrs
  upstream_port              = var.counting_app_port
  app_port                   = var.dashboard_app_port
  app_download_url           = var.dashboard_app_download_url
  app_environment            = { COUNTING_SERVICE_URL = local.counting_service_url }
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
  allowed_ingress_cidrs      = var.dashboard_private_subnet_cidrs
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

module "tgw" {
  source = "../../modules/transit-gateway"

  name            = local.name
  description     = "${local.name} TGW connecting Dashboard and Counting VPCs (Simple Routing)"
  amazon_side_asn = var.tgw_amazon_side_asn

  vpc_attachments = {
    dashboard = {
      vpc_id     = module.dashboard.vpc_id
      subnet_ids = module.dashboard.private_subnet_ids
      vpc_route_tables = {
        public  = module.dashboard.public_route_table_id
        private = module.dashboard.private_route_table_id
      }
      vpc_route_cidrs = [var.counting_vpc_cidr]
    }
    counting = {
      vpc_id     = module.counting.vpc_id
      subnet_ids = module.counting.private_subnet_ids
      vpc_route_tables = {
        private = module.counting.private_route_table_id
      }
      vpc_route_cidrs = [var.dashboard_vpc_cidr, "0.0.0.0/0"]
    }
  }

  static_routes = {
    to_dashboard = {
      destination_cidr_block = var.dashboard_vpc_cidr
      attachment_key         = "dashboard"
    }
    to_counting = {
      destination_cidr_block = var.counting_vpc_cidr
      attachment_key         = "counting"
    }
    default_egress = {
      destination_cidr_block = "0.0.0.0/0"
      attachment_key         = "dashboard"
    }
  }
}
