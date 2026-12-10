#------------------------------------------------------------------------------
# Private Hosted Zone: internal.helloklaus.xyz
# Simple Routing: A (Alias) counting.internal.helloklaus.xyz -> Counting ALB
#------------------------------------------------------------------------------
resource "aws_route53_zone" "internal" {
  name    = var.private_zone_name
  comment = "${local.name} private zone (Simple Routing)"

  vpc {
    vpc_id = module.dashboard.vpc_id
  }

  vpc {
    vpc_id = module.counting.vpc_id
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
