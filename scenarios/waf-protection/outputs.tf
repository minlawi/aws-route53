output "dashboard_url" {
  description = "Public URL of the Dashboard (via NLB -> Internal ALB + AWS WAF)."
  value       = "http://${module.dashboard.nlb_dns_name}"
}

output "dashboard_nlb_dns_name" {
  description = "DNS name of the public NLB."
  value       = module.dashboard.nlb_dns_name
}

output "dashboard_internal_alb_arn" {
  description = "ARN of the Internal Dashboard ALB protected by AWS WAF."
  value       = module.dashboard.alb_arn
}

output "counting_service_url" {
  description = "Upstream URL used by the Dashboard app."
  value       = local.counting_service_url
}

output "counting_alb_dns_name" {
  description = "DNS name of the Counting internal ALB."
  value       = module.counting.alb_dns_name
}

output "private_zone_id" {
  description = "Route 53 private hosted zone ID."
  value       = aws_route53_zone.internal.zone_id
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

output "waf_summary" {
  description = "Summary of the Regional AWS WAFv2 Web ACL and encrypted CloudWatch Log Group."
  value = {
    web_acl_name     = module.waf.web_acl_name
    web_acl_arn      = module.waf.web_acl_arn
    web_acl_capacity = module.waf.web_acl_capacity
    mode             = var.waf_count_mode_only ? "Count (observe only)" : "Block (enforcing)"
    log_group_name   = module.waf.log_group_name
    console_url      = "https://${var.aws_region}.console.aws.amazon.com/wafv2/homev2/web-acls?region=${var.aws_region}"
  }
}

output "ssm_session_commands" {
  description = "Connect to instances with SSM Session Manager."
  value = {
    dashboard = "aws ssm start-session --profile ${var.aws_profile} --region ${var.aws_region} --target ${module.dashboard.instance_id}"
    counting  = "aws ssm start-session --profile ${var.aws_profile} --region ${var.aws_region} --target ${module.counting.instance_id}"
  }
}

output "testing_commands" {
  description = "Ready-to-run PowerShell commands to verify AWS WAF exploit blocking, rate limiting, and CloudWatch Logs."
  value = {
    "1_normal_request_200"    = "curl.exe -i \"http://${module.dashboard.nlb_dns_name}/\""
    "2_sqli_block_403"        = "curl.exe -i \"http://${module.dashboard.nlb_dns_name}/?id=1'%20OR%20'1'='1\""
    "3_lfi_block_403"         = "curl.exe -i \"http://${module.dashboard.nlb_dns_name}/?file=../../etc/passwd\""
    "4_bad_bot_block_403"     = "curl.exe -i -A \"nikto\" \"http://${module.dashboard.nlb_dns_name}/\""
    "5_rate_limit_flood_429"  = "1..60 | ForEach-Object { curl.exe -s -o NUL -w \"%%{http_code} \" \"http://${module.dashboard.nlb_dns_name}/\" }"
    "6_view_waf_blocked_logs" = var.waf_enable_logging ? "aws logs filter-log-events --profile ${var.aws_profile} --region ${var.aws_region} --log-group-name ${module.waf.log_group_name} --filter-pattern '{ $.action = \"BLOCK\" }'" : "Logging disabled"
  }
}
