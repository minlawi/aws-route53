#------------------------------------------------------------------------------
# Public Route 53 Latency-Based Routing:
#   - Primary Region   -> Public NLB (Alias A + evaluate_target_health = true)
#   - Secondary Region -> Public NLB (Alias A + evaluate_target_health = true)
# All ALBs remain strictly internal-facing behind each Region's Public NLB.
#------------------------------------------------------------------------------
resource "aws_route53_record" "latency_primary" {
  zone_id        = module.public_dns.zone_id
  name           = local.public_fqdn
  type           = "A"
  set_identifier = "dashboard-${var.aws_region}"

  latency_routing_policy {
    region = var.aws_region
  }

  alias {
    name                   = module.dashboard_primary.nlb_dns_name
    zone_id                = module.dashboard_primary.nlb_zone_id
    evaluate_target_health = true
  }
}

resource "aws_route53_record" "latency_secondary" {
  zone_id        = module.public_dns.zone_id
  name           = local.public_fqdn
  type           = "A"
  set_identifier = "dashboard-${var.secondary_aws_region}"

  latency_routing_policy {
    region = var.secondary_aws_region
  }

  alias {
    name                   = module.dashboard_secondary.nlb_dns_name
    zone_id                = module.dashboard_secondary.nlb_zone_id
    evaluate_target_health = true
  }
}

#------------------------------------------------------------------------------
# Private Hosted Zone (internal.example.com by default):
#   - Shared Counting ALB in Primary Region, reachable by both Regional Dashboards
#------------------------------------------------------------------------------
resource "aws_route53_zone" "internal" {
  name    = var.private_zone_name
  comment = "${local.name} private zone (Shared Counting Backend)"

  vpc {
    vpc_id = module.dashboard_primary.vpc_id
  }

  vpc {
    vpc_id = module.counting.vpc_id
  }

  vpc {
    vpc_id     = module.dashboard_secondary.vpc_id
    vpc_region = var.secondary_aws_region
  }

  tags = { Name = "${local.name}-private-zone" }
}

resource "aws_route53_record" "counting" {
  zone_id = aws_route53_zone.internal.zone_id
  name    = local.counting_fqdn
  type    = "A"

  alias {
    name                   = module.counting.alb_dns_name
    zone_id                = module.counting.alb_zone_id
    evaluate_target_health = true
  }
}
