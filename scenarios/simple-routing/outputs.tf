output "dashboard_url" {
  description = "Public URL of the Dashboard (via NLB)."
  value       = "http://${module.dashboard.nlb_dns_name}"
}

output "dashboard_nlb_dns_name" {
  description = "DNS name of the public NLB."
  value       = module.dashboard.nlb_dns_name
}

output "counting_service_url" {
  description = "Upstream URL used by the Dashboard app."
  value       = local.counting_service_url
}

output "counting_alb_dns_name" {
  description = "DNS name of the Counting internal ALB."
  value       = module.counting.alb_dns_name
}

output "vpc_ids" {
  description = "VPC IDs."
  value = {
    dashboard = module.dashboard.vpc_id
    counting  = module.counting.vpc_id
  }
}

output "transit_gateway_id" {
  description = "Transit Gateway ID."
  value       = module.tgw.tgw_id
}

output "nat_gateway_public_ip" {
  description = "Public IP used for centralized egress."
  value       = module.dashboard.nat_gateway_public_ip
}

output "private_zone_id" {
  description = "Route 53 private hosted zone ID."
  value       = aws_route53_zone.internal.zone_id
}

output "ssm_session_commands" {
  description = "Connect to instances with SSM Session Manager."
  value = {
    dashboard = "aws ssm start-session --region ${var.aws_region} --target ${module.dashboard.instance_id}"
    counting  = "aws ssm start-session --region ${var.aws_region} --target ${module.counting.instance_id}"
  }
}
