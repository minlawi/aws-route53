locals {
  name = "${var.project_name}-${var.environment}"

  counting_fqdn        = "${var.counting_record_name}.${var.private_zone_name}"
  counting_service_url = "http://${local.counting_fqdn}:${var.counting_app_port}"

  counting_least_privilege_egress = {
    https = {
      description = "HTTPS egress for bootstrap, SSM, and DynamoDB VPC endpoint"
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
      Scenario    = "failover-routing"
      ManagedBy   = "Terraform"
    },
    var.tags,
  )
}

module "iam_ssm" {
  source = "../../modules/iam-ssm"

  name_prefix = local.name
}

module "counter_db" {
  count  = var.enable_synced_counter ? 1 : 0
  source = "../../modules/dynamodb-global-table"

  table_name          = "${local.name}-counting"
  replica_regions     = [var.secondary_aws_region]
  attach_to_role      = true
  attach_to_role_name = module.iam_ssm.role_name
}

#------------------------------------------------------------------------------
# Primary Region: Dashboard + Counting Primary + Primary TGW
#------------------------------------------------------------------------------
module "dashboard" {
  source = "../../modules/dashboard-stack"

  name                       = local.name
  vpc_cidr                   = var.dashboard_vpc_cidr
  public_subnet_cidrs        = var.dashboard_public_subnet_cidrs
  private_subnet_cidrs       = var.dashboard_private_subnet_cidrs
  nlb_allowed_ingress_cidrs  = var.nlb_allowed_ingress_cidrs
  strict_sg_references       = true
  upstream_cidrs             = concat(var.counting_primary_private_subnet_cidrs, var.counting_secondary_private_subnet_cidrs)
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

module "counting_primary" {
  source = "../../modules/counting-stack"

  name                         = "${local.name}-cnt1"
  vpc_cidr                     = var.counting_primary_vpc_cidr
  private_subnet_cidrs         = var.counting_primary_private_subnet_cidrs
  allowed_ingress_cidrs        = var.dashboard_private_subnet_cidrs
  strict_sg_references         = true
  allow_all_egress             = false
  custom_egress_rules          = local.counting_least_privilege_egress
  app_port                     = var.counting_app_port
  app_download_url             = var.counting_app_download_url
  instance_type                = var.instance_type
  root_volume_size             = var.root_volume_size
  iam_instance_profile_name    = module.iam_ssm.instance_profile_name
  key_name                     = var.key_name
  enable_deletion_protection   = var.enable_deletion_protection
  dynamodb_table_name          = var.enable_synced_counter ? module.counter_db[0].table_name : null
  enable_dynamodb_vpc_endpoint = var.enable_synced_counter
}

module "tgw_primary" {
  source = "../../modules/transit-gateway"

  name            = local.name
  description     = "${local.name} primary TGW (${var.aws_region})"
  amazon_side_asn = var.tgw_amazon_side_asn

  vpc_attachments = {
    dashboard = {
      vpc_id     = module.dashboard.vpc_id
      subnet_ids = module.dashboard.private_subnet_ids
      vpc_route_tables = {
        public  = module.dashboard.public_route_table_id
        private = module.dashboard.private_route_table_id
      }
      # Public RT needs 10.30 & 10.40 return routes from Dashboard NAT back through TGW.
      vpc_route_cidrs = [var.counting_primary_vpc_cidr, var.counting_secondary_vpc_cidr]
    }
    counting_primary = {
      vpc_id     = module.counting_primary.vpc_id
      subnet_ids = module.counting_primary.private_subnet_ids
      vpc_route_tables = {
        private = module.counting_primary.private_route_table_id
      }
      vpc_route_cidrs = [var.dashboard_vpc_cidr, "0.0.0.0/0"]
    }
  }

  static_routes = {
    to_dashboard = {
      destination_cidr_block = var.dashboard_vpc_cidr
      attachment_key         = "dashboard"
    }
    to_counting_primary = {
      destination_cidr_block = var.counting_primary_vpc_cidr
      attachment_key         = "counting_primary"
    }
    default_egress = {
      destination_cidr_block = "0.0.0.0/0"
      attachment_key         = "dashboard"
    }
  }
}

#------------------------------------------------------------------------------
# Secondary Region: Counting Secondary + Secondary TGW + Inter-Region TGW Peering
#------------------------------------------------------------------------------
module "counting_secondary" {
  source = "../../modules/counting-stack"
  providers = {
    aws = aws.secondary
  }

  name                         = "${local.name}-cnt2"
  vpc_cidr                     = var.counting_secondary_vpc_cidr
  private_subnet_cidrs         = var.counting_secondary_private_subnet_cidrs
  allowed_ingress_cidrs        = var.dashboard_private_subnet_cidrs
  strict_sg_references         = true
  allow_all_egress             = false
  custom_egress_rules          = local.counting_least_privilege_egress
  app_port                     = var.counting_app_port
  app_download_url             = var.counting_app_download_url
  instance_type                = var.instance_type
  root_volume_size             = var.root_volume_size
  iam_instance_profile_name    = module.iam_ssm.instance_profile_name
  key_name                     = var.key_name
  enable_deletion_protection   = var.enable_deletion_protection
  dynamodb_table_name          = var.enable_synced_counter ? module.counter_db[0].table_name : null
  enable_dynamodb_vpc_endpoint = var.enable_synced_counter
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
    counting_secondary = {
      vpc_id     = module.counting_secondary.vpc_id
      subnet_ids = module.counting_secondary.private_subnet_ids
      vpc_route_tables = {
        private = module.counting_secondary.private_route_table_id
      }
      # Sends both Dashboard return traffic and 0.0.0.0/0 internet egress via TGW peering.
      vpc_route_cidrs = ["0.0.0.0/0"]
    }
  }

  static_routes = {
    to_counting_secondary = {
      destination_cidr_block = var.counting_secondary_vpc_cidr
      attachment_key         = "counting_secondary"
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
  primary_peering_cidrs        = [var.counting_secondary_vpc_cidr]
  secondary_peering_cidrs      = ["0.0.0.0/0"]
}
