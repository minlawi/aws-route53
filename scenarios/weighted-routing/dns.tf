#------------------------------------------------------------------------------
# Private Hosted Zone: internal.helloklaus.xyz
# Weighted Routing:
#   - counting-v1 (primary region)   -> weight 80 (80%)
#   - counting-v2 (secondary region) -> weight 20 (20%)
# Both use Alias A + evaluate_target_health = true (internal ALB health).
#------------------------------------------------------------------------------
resource "aws_route53_zone" "internal" {
  name    = var.private_zone_name
  comment = "${local.name} private zone (Cross-Region Weighted Routing)"

  vpc {
    vpc_id = module.dashboard.vpc_id
  }

  vpc {
    vpc_id = module.counting_v1.vpc_id
  }

  vpc {
    vpc_id     = module.counting_v2.vpc_id
    vpc_region = var.secondary_aws_region
  }

  tags = { Name = "${local.name}-private-zone" }
}

resource "aws_route53_record" "counting_v1" {
  zone_id        = aws_route53_zone.internal.zone_id
  name           = local.counting_fqdn
  type           = "A"
  set_identifier = "counting-v1-${var.aws_region}"

  weighted_routing_policy {
    weight = var.counting_v1_weight
  }

  alias {
    name                   = module.counting_v1.alb_dns_name
    zone_id                = module.counting_v1.alb_zone_id
    evaluate_target_health = true
  }
}

resource "aws_route53_record" "counting_v2" {
  zone_id        = aws_route53_zone.internal.zone_id
  name           = local.counting_fqdn
  type           = "A"
  set_identifier = "counting-v2-${var.secondary_aws_region}"

  weighted_routing_policy {
    weight = var.counting_v2_weight
  }

  alias {
    name                   = module.counting_v2.alb_dns_name
    zone_id                = module.counting_v2.alb_zone_id
    evaluate_target_health = true
  }
}
