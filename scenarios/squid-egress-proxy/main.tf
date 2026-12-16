locals {
  name = "${var.project_name}-${var.environment}"

  counting_fqdn        = "${var.counting_record_name}.${var.private_zone_name}"
  counting_service_url = "http://${local.counting_fqdn}:${var.counting_app_port}"

  proxy_fqdn        = "${var.proxy_record_name}.${var.private_zone_name}"
  proxy_service_url = "http://${local.proxy_fqdn}:${var.squid_proxy_port}"

  # Counting EC2 can ONLY reach the Squid Internal NLB on TCP/3128 inside Dashboard private subnets.
  # No direct TCP/443 or 0.0.0.0/0 egress rule is permitted.
  counting_proxy_only_egress = {
    for idx, cidr in var.dashboard_private_subnet_cidrs : "squid_${idx}" => {
      description = "Outbound HTTP/HTTPS only via Squid proxy NLB in Dashboard private subnet ${cidr}"
      ip_protocol = "tcp"
      from_port   = var.squid_proxy_port
      to_port     = var.squid_proxy_port
      cidr_ipv4   = cidr
    }
  }

  common_tags = merge(
    {
      Project     = var.project_name
      Environment = var.environment
      Scenario    = "squid-egress-proxy"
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

  name                      = local.name
  vpc_cidr                  = var.dashboard_vpc_cidr
  public_subnet_cidrs       = var.dashboard_public_subnet_cidrs
  private_subnet_cidrs      = var.dashboard_private_subnet_cidrs
  nlb_allowed_ingress_cidrs = var.nlb_allowed_ingress_cidrs
  strict_sg_references      = true
  upstream_cidrs            = var.counting_private_subnet_cidrs
  upstream_port             = var.counting_app_port
  app_port                  = var.dashboard_app_port
  app_download_url          = var.dashboard_app_download_url
  use_region_info_page      = var.enable_waf && var.enable_live_monitor
  region_label              = var.region_label
  enable_waf_monitor        = var.enable_waf && var.enable_live_monitor
  waf_monitor_config = (var.enable_waf && var.enable_live_monitor) ? {
    web_acl_name      = module.waf[0].web_acl_name
    web_acl_arn       = module.waf[0].web_acl_arn
    log_group_name    = coalesce(module.waf[0].log_group_name, "")
    rate_limit_metric = module.waf[0].rule_metric_names.rate_limit
    common_metric     = module.waf[0].rule_metric_names.common_rules
    known_bad_metric  = module.waf[0].rule_metric_names.known_bad_inputs
    sqli_metric       = module.waf[0].rule_metric_names.sqli_rules
  } : null
  squid_stats_url            = (var.enable_waf && var.enable_live_monitor) ? "http://${module.squid.instance_private_ip}:${var.squid_stats_port}/stats" : null
  squid_proxy_url            = local.proxy_service_url
  squid_no_proxy             = "169.254.169.254,localhost,127.0.0.1,.${var.private_zone_name},${module.squid.instance_private_ip}"
  allow_direct_https_egress  = false
  app_environment            = { COUNTING_SERVICE_URL = local.counting_service_url }
  instance_type              = var.instance_type
  root_volume_size           = var.root_volume_size
  iam_instance_profile_name  = module.iam_ssm.instance_profile_name
  key_name                   = var.key_name
  enable_deletion_protection = var.enable_deletion_protection
}

module "squid" {
  source = "../../modules/squid-proxy"

  name                 = local.name
  vpc_id               = module.dashboard.vpc_id
  subnet_ids           = module.dashboard.private_subnet_ids
  allowed_client_cidrs = concat(var.counting_private_subnet_cidrs, var.dashboard_private_subnet_cidrs)
  proxy_port           = var.squid_proxy_port
  allowed_domains = distinct(concat(
    var.squid_allowed_domains,
    (var.enable_waf && var.enable_live_monitor) ? [
      "aws.amazon.com",
      "wafv2.${var.aws_region}.amazonaws.com",
      "logs.${var.aws_region}.amazonaws.com",
    ] : []
  ))
  allowed_domain_regexes     = var.squid_allowed_domain_regexes
  allow_ssm_endpoints        = var.squid_allow_ssm_endpoints
  enable_stats_api           = var.enable_live_monitor
  stats_port                 = var.squid_stats_port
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
  custom_egress_rules        = local.counting_proxy_only_egress
  egress_proxy_url           = local.proxy_service_url
  egress_no_proxy            = "169.254.169.254,localhost,127.0.0.1,.${var.private_zone_name}"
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
  description     = "${local.name} TGW connecting Dashboard and Counting VPCs (Squid Egress Proxy)"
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
      # NO 0.0.0.0/0 route: Counting can only reach Dashboard VPC (Squid NLB TCP/3128).
      vpc_route_cidrs = [var.dashboard_vpc_cidr]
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
  }
}

#------------------------------------------------------------------------------
# Inbound AWS WAFv2 (Regional Web ACL on Internal Dashboard ALB)
#------------------------------------------------------------------------------
module "waf" {
  count  = var.enable_waf ? 1 : 0
  source = "../../modules/waf-regional"

  name = local.name

  associated_resource_arns = {
    dashboard_alb = module.dashboard.alb_arn
  }

  count_mode_only              = var.waf_count_mode_only
  rate_limit                   = var.waf_rate_limit
  rate_limit_window_sec        = var.waf_rate_limit_window_sec
  rate_limit_response_code     = var.waf_rate_limit_response_code
  rate_limit_exempt_uri_prefix = var.waf_rate_limit_exempt_uri_prefix
  enable_logging               = var.waf_enable_logging
  log_retention_days           = var.waf_log_retention_days
  redacted_headers             = var.waf_redacted_headers
}

#------------------------------------------------------------------------------
# Least-Privilege SG Rules & IAM Policy for Live WAF + Squid Monitor
#------------------------------------------------------------------------------
resource "aws_vpc_security_group_egress_rule" "dashboard_to_squid_proxy" {
  security_group_id            = module.dashboard.dashboard_app_sg_id
  description                  = "Route Dashboard outbound HTTP/HTTPS through Squid Internal NLB"
  ip_protocol                  = "tcp"
  from_port                    = var.squid_proxy_port
  to_port                      = var.squid_proxy_port
  referenced_security_group_id = module.squid.nlb_sg_id
}

resource "aws_vpc_security_group_egress_rule" "dashboard_to_squid_stats" {
  count = var.enable_live_monitor ? 1 : 0

  security_group_id            = module.dashboard.dashboard_app_sg_id
  description                  = "Poll read-only Squid access log stats helper"
  ip_protocol                  = "tcp"
  from_port                    = var.squid_stats_port
  to_port                      = var.squid_stats_port
  referenced_security_group_id = module.squid.proxy_sg_id
}

resource "aws_vpc_security_group_ingress_rule" "squid_stats_from_dashboard" {
  count = var.enable_live_monitor ? 1 : 0

  security_group_id            = module.squid.proxy_sg_id
  description                  = "Allow Dashboard App SG to poll read-only Squid stats"
  ip_protocol                  = "tcp"
  from_port                    = var.squid_stats_port
  to_port                      = var.squid_stats_port
  referenced_security_group_id = module.dashboard.dashboard_app_sg_id
}

data "aws_iam_policy_document" "waf_monitor" {
  count = (var.enable_waf && var.enable_live_monitor) ? 1 : 0

  statement {
    sid       = "AllowWafSampledRead"
    effect    = "Allow"
    actions   = ["wafv2:GetSampledRequests", "wafv2:GetWebACL"]
    resources = [module.waf[0].web_acl_arn]
  }

  dynamic "statement" {
    for_each = var.waf_enable_logging ? [1] : []

    content {
      sid       = "AllowWafCloudWatchLogsRead"
      effect    = "Allow"
      actions   = ["logs:FilterLogEvents", "logs:DescribeLogStreams"]
      resources = ["${module.waf[0].log_group_arn}:*"]
    }
  }

  dynamic "statement" {
    for_each = var.waf_enable_logging ? [1] : []

    content {
      sid       = "AllowWafLogsKmsDecrypt"
      effect    = "Allow"
      actions   = ["kms:Decrypt", "kms:DescribeKey"]
      resources = [module.waf[0].kms_key_arn]
    }
  }
}

resource "aws_iam_role_policy" "waf_monitor" {
  count = (var.enable_waf && var.enable_live_monitor) ? 1 : 0

  name   = "${local.name}-waf-monitor-read"
  role   = module.iam_ssm.role_name
  policy = data.aws_iam_policy_document.waf_monitor[0].json
}
