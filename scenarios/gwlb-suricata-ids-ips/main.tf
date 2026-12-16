locals {
  name = "${var.project_name}-${var.environment}"

  counting_fqdn        = "${var.counting_record_name}.${var.private_zone_name}"
  counting_service_url = "http://${local.counting_fqdn}:${var.counting_app_port}"

  proxy_fqdn        = "${var.proxy_record_name}.${var.private_zone_name}"
  proxy_service_url = "http://${local.proxy_fqdn}:${var.squid_proxy_port}"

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
      Scenario    = "gwlb-suricata-ids-ips"
      ManagedBy   = "Terraform"
    },
    var.tags,
  )
}

resource "random_password" "suricata_test_token" {
  length  = 24
  special = false
}

#------------------------------------------------------------------------------
# IAM Roles & Instance Profiles (Least Privilege)
#------------------------------------------------------------------------------
module "iam_ssm" {
  source = "../../modules/iam-ssm"

  name_prefix = local.name
}

data "aws_iam_policy_document" "suricata_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "suricata" {
  name_prefix        = "${local.name}-suri-"
  assume_role_policy = data.aws_iam_policy_document.suricata_assume.json
}

resource "aws_iam_role_policy_attachment" "suricata_ssm" {
  role       = aws_iam_role.suricata.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "suricata_logs_write" {
  statement {
    sid       = "AllowSuricataCloudWatchLogsWrite"
    effect    = "Allow"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]
    resources = ["${module.inspection.suricata_log_group_arn}:*"]
  }
}

resource "aws_iam_role_policy" "suricata_logs_write" {
  name   = "${local.name}-suricata-logs-write"
  role   = aws_iam_role.suricata.name
  policy = data.aws_iam_policy_document.suricata_logs_write.json
}

resource "aws_iam_instance_profile" "suricata" {
  name_prefix = "${local.name}-suri-"
  role        = aws_iam_role.suricata.name
}

#------------------------------------------------------------------------------
# Inspection VPC: GWLB + Ubuntu Suricata (No gwlbtun) + 1 Regional NAT GW
#------------------------------------------------------------------------------
module "inspection" {
  source = "../../modules/gwlb-suricata"

  name                       = local.name
  vpc_cidr                   = var.inspection_vpc_cidr
  az_count                   = var.inspection_az_count
  gwlbe_central_subnet_cidrs = var.inspection_gwlbe_central_subnet_cidrs
  tgw_attach_subnet_cidrs    = var.inspection_tgw_attach_subnet_cidrs
  appliance_subnet_cidrs     = var.inspection_appliance_subnet_cidrs
  nat_gateway_mode           = var.nat_gateway_mode
  suricata_az_count          = var.suricata_az_count
  spoke_vpc_cidrs            = [var.dashboard_vpc_cidr, var.counting_vpc_cidr]
  instance_type              = var.suricata_instance_type
  iam_instance_profile_name  = aws_iam_instance_profile.suricata.name
  key_name                   = var.key_name
  log_retention_days         = var.waf_log_retention_days
  enable_deletion_protection = var.enable_deletion_protection
}

#------------------------------------------------------------------------------
# Dashboard VPC (10.10.0.0/16): No NAT GW here; Ingress GWLBE + WAF + Squid + 3-in-1 UI
#------------------------------------------------------------------------------
module "dashboard" {
  source = "../../modules/dashboard-stack"

  name                                   = local.name
  vpc_cidr                               = var.dashboard_vpc_cidr
  public_subnet_cidrs                    = var.dashboard_public_subnet_cidrs
  private_subnet_cidrs                   = var.dashboard_private_subnet_cidrs
  enable_nat_gateway                     = false
  enable_public_route_table_associations = false
  nlb_allowed_ingress_cidrs              = var.nlb_allowed_ingress_cidrs
  strict_sg_references                   = true
  upstream_cidrs                         = var.counting_private_subnet_cidrs
  upstream_port                          = var.counting_app_port
  app_port                               = var.dashboard_app_port
  use_region_info_page                   = true
  region_label                           = var.region_label
  enable_waf_monitor                     = true
  waf_monitor_config = {
    web_acl_name      = module.waf.web_acl_name
    web_acl_arn       = module.waf.web_acl_arn
    log_group_name    = coalesce(module.waf.log_group_name, "")
    rate_limit_metric = module.waf.rule_metric_names.rate_limit
    common_metric     = module.waf.rule_metric_names.common_rules
    known_bad_metric  = module.waf.rule_metric_names.known_bad_inputs
    sqli_metric       = module.waf.rule_metric_names.sqli_rules
  }
  squid_stats_url = "http://${module.squid.instance_private_ip}:${var.squid_stats_port}/stats"
  squid_proxy_url = local.proxy_service_url
  squid_no_proxy  = "169.254.169.254,localhost,127.0.0.1,.${var.private_zone_name},${module.squid.instance_private_ip}"
  suricata_monitor_config = {
    log_group_name = module.inspection.suricata_log_group_name
    test_token     = random_password.suricata_test_token.result
  }
  allow_direct_https_egress  = false
  app_environment            = { COUNTING_SERVICE_URL = local.counting_service_url }
  instance_type              = var.instance_type
  root_volume_size           = var.root_volume_size
  iam_instance_profile_name  = module.iam_ssm.instance_profile_name
  key_name                   = var.key_name
  enable_deletion_protection = var.enable_deletion_protection
}

module "waf" {
  source = "../../modules/waf-regional"

  name = local.name

  associated_resource_arns = {
    dashboard_alb = module.dashboard.alb_arn
  }

  rate_limit                   = var.waf_rate_limit_requests
  rate_limit_window_sec        = 60
  rate_limit_response_code     = 429
  rate_limit_exempt_uri_prefix = "/health"
  enable_logging               = true
  log_retention_days           = var.waf_log_retention_days
  redacted_headers             = ["authorization", "cookie"]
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
    [
      "aws.amazon.com",
      "wafv2.${var.aws_region}.amazonaws.com",
      "logs.${var.aws_region}.amazonaws.com",
    ]
  ))
  allowed_domain_regexes     = var.squid_allowed_domain_regexes
  allow_ssm_endpoints        = true
  enable_stats_api           = true
  stats_port                 = var.squid_stats_port
  instance_type              = var.instance_type
  root_volume_size           = var.root_volume_size
  iam_instance_profile_name  = module.iam_ssm.instance_profile_name
  key_name                   = var.key_name
  enable_deletion_protection = var.enable_deletion_protection
}

#------------------------------------------------------------------------------
# Counting VPC (10.20.0.0/16): Private-Only, Proxy-Only Egress + Least-Privilege NACL
#------------------------------------------------------------------------------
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

resource "aws_network_acl" "counting_private" {
  vpc_id     = module.counting.vpc_id
  subnet_ids = module.counting.private_subnet_ids
  tags       = { Name = "${local.name}-counting-private-nacl" }

  # Inbound: Counting app port from Dashboard VPC + local VPC + ephemeral return from Squid
  ingress {
    rule_no    = 100
    protocol   = "tcp"
    action     = "allow"
    cidr_block = var.dashboard_vpc_cidr
    from_port  = var.counting_app_port
    to_port    = var.counting_app_port
  }
  ingress {
    rule_no    = 105
    protocol   = "tcp"
    action     = "allow"
    cidr_block = var.counting_vpc_cidr
    from_port  = var.counting_app_port
    to_port    = var.counting_app_port
  }
  ingress {
    rule_no    = 110
    protocol   = "tcp"
    action     = "allow"
    cidr_block = var.counting_vpc_cidr
    from_port  = 1024
    to_port    = 65535
  }
  ingress {
    rule_no    = 120
    protocol   = "tcp"
    action     = "allow"
    cidr_block = var.dashboard_vpc_cidr
    from_port  = 1024
    to_port    = 65535
  }

  # Outbound: Squid proxy port to Dashboard VPC + local VPC + ephemeral responses
  egress {
    rule_no    = 100
    protocol   = "tcp"
    action     = "allow"
    cidr_block = var.dashboard_vpc_cidr
    from_port  = var.squid_proxy_port
    to_port    = var.squid_proxy_port
  }
  egress {
    rule_no    = 105
    protocol   = "tcp"
    action     = "allow"
    cidr_block = var.counting_vpc_cidr
    from_port  = var.counting_app_port
    to_port    = var.counting_app_port
  }
  egress {
    rule_no    = 110
    protocol   = "tcp"
    action     = "allow"
    cidr_block = var.counting_vpc_cidr
    from_port  = 1024
    to_port    = 65535
  }
  egress {
    rule_no    = 120
    protocol   = "tcp"
    action     = "allow"
    cidr_block = var.dashboard_vpc_cidr
    from_port  = 1024
    to_port    = 65535
  }
}

#------------------------------------------------------------------------------
# Least-Privilege SG Rules & Scoped Read-Only IAM Policy for 3-in-1 Dashboard UI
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
  security_group_id            = module.dashboard.dashboard_app_sg_id
  description                  = "Poll read-only Squid access log stats helper"
  ip_protocol                  = "tcp"
  from_port                    = var.squid_stats_port
  to_port                      = var.squid_stats_port
  referenced_security_group_id = module.squid.proxy_sg_id
}

resource "aws_vpc_security_group_ingress_rule" "squid_stats_from_dashboard" {
  security_group_id            = module.squid.proxy_sg_id
  description                  = "Allow Dashboard App SG to poll read-only Squid stats"
  ip_protocol                  = "tcp"
  from_port                    = var.squid_stats_port
  to_port                      = var.squid_stats_port
  referenced_security_group_id = module.dashboard.dashboard_app_sg_id
}

data "aws_iam_policy_document" "dashboard_monitors" {
  statement {
    sid       = "AllowWafSampledRead"
    effect    = "Allow"
    actions   = ["wafv2:GetSampledRequests", "wafv2:GetWebACL"]
    resources = [module.waf.web_acl_arn]
  }

  statement {
    sid       = "AllowWafAndSuricataLogsRead"
    effect    = "Allow"
    actions   = ["logs:FilterLogEvents", "logs:DescribeLogStreams"]
    resources = ["${module.waf.log_group_arn}:*", "${module.inspection.suricata_log_group_arn}:*"]
  }

  statement {
    sid       = "AllowWafLogsKmsDecrypt"
    effect    = "Allow"
    actions   = ["kms:Decrypt", "kms:DescribeKey"]
    resources = [module.waf.kms_key_arn]
  }
}

resource "aws_iam_role_policy" "dashboard_monitors" {
  name   = "${local.name}-dashboard-monitors-read"
  role   = module.iam_ssm.role_name
  policy = data.aws_iam_policy_document.dashboard_monitors.json
}
