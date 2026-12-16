output "dashboard_url" {
  description = "Public URL of the Dashboard (via NLB)."
  value       = "http://${module.dashboard.nlb_dns_name}"
}

output "counting_service_url" {
  description = "Upstream URL used by the Dashboard app."
  value       = local.counting_service_url
}

output "proxy_service_url" {
  description = "Internal Squid forward proxy URL used by Counting EC2."
  value       = local.proxy_service_url
}

output "squid_nlb_dns_name" {
  description = "DNS name of the Squid Internal NLB."
  value       = module.squid.nlb_dns_name
}

output "squid_allowed_domains" {
  description = "Approved domains configured in Squid."
  value       = module.squid.effective_allowed_domains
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

output "waf_summary" {
  description = "Summary of the Regional AWS WAFv2 Web ACL protecting the Internal Dashboard ALB."
  value = var.enable_waf ? {
    web_acl_name     = module.waf[0].web_acl_name
    web_acl_arn      = module.waf[0].web_acl_arn
    web_acl_capacity = module.waf[0].web_acl_capacity
    mode             = var.waf_count_mode_only ? "Count (observe only)" : "Block (enforcing)"
    log_group_name   = module.waf[0].log_group_name
    console_url      = "https://${var.aws_region}.console.aws.amazon.com/wafv2/homev2/web-acls?region=${var.aws_region}"
  } : null
}

output "ssm_session_commands" {
  description = "Connect to EC2 instances with SSM Session Manager."
  value = {
    dashboard = "aws ssm start-session --profile ${var.aws_profile} --region ${var.aws_region} --target ${module.dashboard.instance_id}"
    counting  = "aws ssm start-session --profile ${var.aws_profile} --region ${var.aws_region} --target ${module.counting.instance_id}"
    squid     = "aws ssm start-session --profile ${var.aws_profile} --region ${var.aws_region} --target ${module.squid.instance_id}"
  }
}

# output "testing_commands" {
#   description = "Ready-to-run SSM commands to verify Squid domain allowlisting, 403 denies, and direct-egress blocking."
#   value = {
#     "1_allowed_domain_github"  = "aws ssm send-command --profile ${var.aws_profile} --region ${var.aws_region} --instance-ids ${module.counting.instance_id} --document-name AWS-RunShellScript --parameters 'commands=curl -sI -x ${local.proxy_service_url} https://github.com | head -n 5'"
#     "2_denied_domain_example"  = "aws ssm send-command --profile ${var.aws_profile} --region ${var.aws_region} --instance-ids ${module.counting.instance_id} --document-name AWS-RunShellScript --parameters 'commands=curl -sI -x ${local.proxy_service_url} https://example.com | head -n 5'"
#     "3_direct_bypass_blocked"  = "aws ssm send-command --profile ${var.aws_profile} --region ${var.aws_region} --instance-ids ${module.counting.instance_id} --document-name AWS-RunShellScript --parameters 'commands=curl -sI --noproxy \"*\" --max-time 5 https://github.com || echo DIRECT_EGRESS_BLOCKED'"
#     "4_view_squid_access_logs" = "aws ssm send-command --profile ${var.aws_profile} --region ${var.aws_region} --instance-ids ${module.squid.instance_id} --document-name AWS-RunShellScript --parameters 'commands=sudo tail -n 20 /var/log/squid/access.log'"
#   }
# }
