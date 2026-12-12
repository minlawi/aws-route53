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
      Scenario    = "waf-protection"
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
  use_region_info_page      = var.use_region_info_page
  region_label              = var.region_label
  enable_waf_monitor        = var.enable_waf_monitor
  waf_monitor_config = var.enable_waf_monitor ? {
    web_acl_name      = module.waf.web_acl_name
    web_acl_arn       = module.waf.web_acl_arn
    log_group_name    = coalesce(module.waf.log_group_name, "")
    rate_limit_metric = module.waf.rule_metric_names.rate_limit
    common_metric     = module.waf.rule_metric_names.common_rules
    known_bad_metric  = module.waf.rule_metric_names.known_bad_inputs
    sqli_metric       = module.waf.rule_metric_names.sqli_rules
  } : null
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
  description     = "${local.name} TGW connecting Dashboard and Counting VPCs (WAF Protection)"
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

module "waf" {
  source = "../../modules/waf-regional"

  name = local.name

  # AWS WAF attaches at Layer 7 to the Internal Dashboard ALB (not the Layer 4 NLB).
  # The Public NLB preserves client IPv4 addresses on its ALB target group so WAF sees real client IPs.
  associated_resource_arns = {
    dashboard_alb = module.dashboard.alb_arn
  }

  count_mode_only                  = var.waf_count_mode_only
  enable_rate_limit                = var.waf_enable_rate_limit
  rate_limit                       = var.waf_rate_limit
  rate_limit_window_sec            = var.waf_rate_limit_window_sec
  rate_limit_response_code         = var.waf_rate_limit_response_code
  rate_limit_exempt_uri_prefix     = var.waf_rate_limit_exempt_uri_prefix
  enable_common_rule_set           = var.waf_enable_common_rule_set
  common_rule_set_count_overrides  = var.waf_common_rule_set_count_overrides
  enable_known_bad_inputs_rule_set = var.waf_enable_known_bad_inputs_rule_set
  enable_sqli_rule_set             = var.waf_enable_sqli_rule_set
  enable_logging                   = var.waf_enable_logging
  log_retention_days               = var.waf_log_retention_days
  redacted_headers                 = var.waf_redacted_headers
}

#------------------------------------------------------------------------------
# Least-Privilege Read-Only IAM Policy for the Live WAF Dashboard Monitor
#------------------------------------------------------------------------------
data "aws_iam_policy_document" "waf_monitor" {
  count = var.enable_waf_monitor ? 1 : 0

  statement {
    sid       = "AllowWafSampledRead"
    effect    = "Allow"
    actions   = ["wafv2:GetSampledRequests", "wafv2:GetWebACL"]
    resources = [module.waf.web_acl_arn]
  }

  dynamic "statement" {
    for_each = var.waf_enable_logging ? [1] : []

    content {
      sid       = "AllowWafCloudWatchLogsRead"
      effect    = "Allow"
      actions   = ["logs:FilterLogEvents", "logs:DescribeLogStreams"]
      resources = ["${module.waf.log_group_arn}:*"]
    }
  }

  dynamic "statement" {
    for_each = var.waf_enable_logging ? [1] : []

    content {
      sid       = "AllowWafLogsKmsDecrypt"
      effect    = "Allow"
      actions   = ["kms:Decrypt", "kms:DescribeKey"]
      resources = [module.waf.kms_key_arn]
    }
  }
}

resource "aws_iam_role_policy" "waf_monitor" {
  count = var.enable_waf_monitor ? 1 : 0

  name   = "${local.name}-waf-monitor-read"
  role   = module.iam_ssm.role_name
  policy = data.aws_iam_policy_document.waf_monitor[0].json
}
