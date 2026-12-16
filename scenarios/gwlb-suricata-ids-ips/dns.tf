resource "aws_route53_zone" "internal" {
  name = var.private_zone_name

  vpc {
    vpc_id = module.dashboard.vpc_id
  }

  lifecycle {
    ignore_changes = [vpc]
  }

  tags = { Name = "${local.name}-private-zone" }
}

resource "aws_route53_zone_association" "counting" {
  zone_id = aws_route53_zone.internal.zone_id
  vpc_id  = module.counting.vpc_id
}

resource "aws_route53_zone_association" "inspection" {
  zone_id = aws_route53_zone.internal.zone_id
  vpc_id  = module.inspection.vpc_id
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
