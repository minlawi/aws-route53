output "public_url" {
  description = "Geolocation-routed public URL (via Cloudflare NS delegation -> Route 53 -> country-matched Public NLB)."
  value       = "http://${local.public_fqdn}"
}

output "delegated_zone_name" {
  description = "Delegated Route 53 public hosted zone name."
  value       = module.public_dns.zone_name
}

output "route53_name_servers" {
  description = "Route 53 authoritative name servers (automatically added as NS records in Cloudflare when enabled)."
  value       = module.public_dns.name_servers
}

output "regional_nlb_urls" {
  description = "Direct Public NLB URLs for each region (useful for comparing directly)."
  value = {
    primary   = "http://${module.dashboard_primary.nlb_dns_name}"
    secondary = "http://${module.dashboard_secondary.nlb_dns_name}"
  }
}

output "counting_service_url" {
  description = "Upstream Counting service URL shared by both regional Dashboards."
  value       = local.counting_service_url
}

output "counting_alb_dns_name" {
  description = "DNS name of the shared Counting internal ALB."
  value       = module.counting.alb_dns_name
}

output "private_zone_id" {
  description = "Route 53 private hosted zone ID."
  value       = aws_route53_zone.internal.zone_id
}

output "geolocation_routing_summary" {
  description = "Route 53 geolocation routing rules."
  value = {
    fqdn                                   = local.public_fqdn
    "country_${var.primary_geo_country}"   = "${var.aws_region} -> ${module.dashboard_primary.nlb_dns_name}"
    "country_${var.secondary_geo_country}" = "${var.secondary_aws_region} -> ${module.dashboard_secondary.nlb_dns_name}"
    "country_*"                            = "${var.default_geo_target} (${var.default_geo_target == "primary" ? var.aws_region : var.secondary_aws_region})"
  }
}

output "vpc_ids" {
  description = "VPC IDs."
  value = {
    dashboard_primary   = module.dashboard_primary.vpc_id
    dashboard_secondary = module.dashboard_secondary.vpc_id
    counting            = module.counting.vpc_id
  }
}

output "transit_gateway_ids" {
  description = "Transit Gateway IDs."
  value = {
    primary   = module.tgw_primary.tgw_id
    secondary = module.tgw_secondary.tgw_id
  }
}

output "tgw_peering_attachment_id" {
  description = "Inter-region Transit Gateway peering attachment ID."
  value       = module.tgw_peering.peering_attachment_id
}

output "ssm_session_commands" {
  description = "Connect to EC2 instances with SSM Session Manager."
  value = {
    dashboard_primary   = "aws ssm start-session --profile ${var.aws_profile} --region ${var.aws_region} --target ${module.dashboard_primary.instance_id}"
    dashboard_secondary = "aws ssm start-session --profile ${var.aws_profile} --region ${var.secondary_aws_region} --target ${module.dashboard_secondary.instance_id}"
    counting            = "aws ssm start-session --profile ${var.aws_profile} --region ${var.aws_region} --target ${module.counting.instance_id}"
  }
}

output "testing_commands" {
  description = "Ready-to-run SSM and DNS commands to verify geolocation routing and hierarchy fallback."
  value = {
    dns_lookup        = "nslookup ${local.public_fqdn}"
    stop_primary_app  = "aws ssm send-command --profile ${var.aws_profile} --region ${var.aws_region} --instance-ids ${module.dashboard_primary.instance_id} --document-name AWS-RunShellScript --parameters 'commands=sudo systemctl stop dashboard-service'"
    start_primary_app = "aws ssm send-command --profile ${var.aws_profile} --region ${var.aws_region} --instance-ids ${module.dashboard_primary.instance_id} --document-name AWS-RunShellScript --parameters 'commands=sudo systemctl start dashboard-service'"
    stop_sec_app      = "aws ssm send-command --profile ${var.aws_profile} --region ${var.secondary_aws_region} --instance-ids ${module.dashboard_secondary.instance_id} --document-name AWS-RunShellScript --parameters 'commands=sudo systemctl stop dashboard-service'"
    start_sec_app     = "aws ssm send-command --profile ${var.aws_profile} --region ${var.secondary_aws_region} --instance-ids ${module.dashboard_secondary.instance_id} --document-name AWS-RunShellScript --parameters 'commands=sudo systemctl start dashboard-service'"
  }
}
