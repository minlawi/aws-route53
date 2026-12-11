#------------------------------------------------------------------------------
# Private Hosted Zone (internal.example.com by default)
# Failover Routing (Active-Passive):
#   - counting-primary   (primary region)   -> PRIMARY   (100% when healthy)
#   - counting-secondary (secondary region) -> SECONDARY (standby until primary fails)
# Both use Alias A + evaluate_target_health = true (internal ALB health).
#------------------------------------------------------------------------------
resource "aws_route53_zone" "internal" {
  name    = var.private_zone_name
  comment = "${local.name} private zone (Cross-Region Failover Routing)"

  vpc {
    vpc_id = module.dashboard.vpc_id
  }

  vpc {
    vpc_id = module.counting_primary.vpc_id
  }

  vpc {
    vpc_id     = module.counting_secondary.vpc_id
    vpc_region = var.secondary_aws_region
  }

  tags = { Name = "${local.name}-private-zone" }
}

resource "aws_route53_record" "counting_primary" {
  zone_id        = aws_route53_zone.internal.zone_id
  name           = local.counting_fqdn
  type           = "A"
  set_identifier = "counting-primary-${var.aws_region}"

  failover_routing_policy {
    type = "PRIMARY"
  }

  alias {
    name                   = module.counting_primary.alb_dns_name
    zone_id                = module.counting_primary.alb_zone_id
    evaluate_target_health = true
  }
}

resource "aws_route53_record" "counting_secondary" {
  zone_id        = aws_route53_zone.internal.zone_id
  name           = local.counting_fqdn
  type           = "A"
  set_identifier = "counting-secondary-${var.secondary_aws_region}"

  failover_routing_policy {
    type = "SECONDARY"
  }

  alias {
    name                   = module.counting_secondary.alb_dns_name
    zone_id                = module.counting_secondary.alb_zone_id
    evaluate_target_health = true
  }
}
