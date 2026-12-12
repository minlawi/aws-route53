#------------------------------------------------------------------------------
# Public Route 53 Geolocation Routing:
#   - primary_geo_country   (SG) -> Primary Public NLB
#   - secondary_geo_country (US) -> Secondary Public NLB
#   - "*" Default                -> Fallback for all other countries / unhealthy country records
# All ALBs remain strictly internal-facing behind each Region's Public NLB.
#------------------------------------------------------------------------------
locals {
  default_nlb_dns_name = var.default_geo_target == "primary" ? module.dashboard_primary.nlb_dns_name : module.dashboard_secondary.nlb_dns_name
  default_nlb_zone_id  = var.default_geo_target == "primary" ? module.dashboard_primary.nlb_zone_id : module.dashboard_secondary.nlb_zone_id
}

resource "aws_route53_record" "geo_primary" {
  zone_id        = module.public_dns.zone_id
  name           = local.public_fqdn
  type           = "A"
  set_identifier = "geo-${var.primary_geo_country}-${var.aws_region}"

  geolocation_routing_policy {
    country = var.primary_geo_country
  }

  alias {
    name                   = module.dashboard_primary.nlb_dns_name
    zone_id                = module.dashboard_primary.nlb_zone_id
    evaluate_target_health = true
  }
}

resource "aws_route53_record" "geo_secondary" {
  zone_id        = module.public_dns.zone_id
  name           = local.public_fqdn
  type           = "A"
  set_identifier = "geo-${var.secondary_geo_country}-${var.secondary_aws_region}"

  geolocation_routing_policy {
    country = var.secondary_geo_country
  }

  alias {
    name                   = module.dashboard_secondary.nlb_dns_name
    zone_id                = module.dashboard_secondary.nlb_zone_id
    evaluate_target_health = true
  }
}

resource "aws_route53_record" "geo_default" {
  zone_id        = module.public_dns.zone_id
  name           = local.public_fqdn
  type           = "A"
  set_identifier = "geo-default"

  geolocation_routing_policy {
    country = "*"
  }

  alias {
    name                   = local.default_nlb_dns_name
    zone_id                = local.default_nlb_zone_id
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
