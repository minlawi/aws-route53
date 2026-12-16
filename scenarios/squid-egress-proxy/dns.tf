#------------------------------------------------------------------------------
# Private Hosted Zone: internal.example.com
# - counting.internal.example.com -> Counting Internal ALB
# - proxy.internal.example.com    -> Squid Internal NLB (TCP/3128)
#------------------------------------------------------------------------------
resource "aws_route53_zone" "internal" {
  name    = var.private_zone_name
  comment = "${local.name} private zone (Squid Egress Proxy)"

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

resource "aws_route53_record" "proxy" {
  zone_id = aws_route53_zone.internal.zone_id
  name    = local.proxy_fqdn
  type    = "A"

  alias {
    name                   = module.squid.nlb_dns_name
    zone_id                = module.squid.nlb_zone_id
    evaluate_target_health = true
  }
}
