output "zone_id" {
  description = "Route 53 public hosted zone ID."
  value       = aws_route53_zone.public.zone_id
}

output "zone_name" {
  description = "Delegated public zone FQDN."
  value       = aws_route53_zone.public.name
}

output "name_servers" {
  description = "Authoritative Route 53 name servers for the delegated public zone."
  value       = aws_route53_zone.public.name_servers
}
