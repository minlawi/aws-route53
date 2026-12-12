locals {
  zone_name = "${var.public_subdomain}.${var.parent_domain}"
}

resource "aws_route53_zone" "public" {
  name    = local.zone_name
  comment = "${var.name} delegated public zone"

  tags = merge(
    { Name = "${var.name}-public-zone" },
    var.tags,
  )
}

resource "cloudflare_dns_record" "ns_delegation" {
  count = var.enable_cloudflare_delegation ? 4 : 0

  zone_id = var.cloudflare_zone_id
  name    = local.zone_name
  type    = "NS"
  content = aws_route53_zone.public.name_servers[count.index]
  ttl     = var.ns_ttl
  proxied = false
  comment = "Delegate ${local.zone_name} to AWS Route 53 (${var.name})"
}
