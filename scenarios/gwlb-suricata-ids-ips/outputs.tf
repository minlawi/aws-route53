output "dashboard_url" {
  description = "Public URL of the 3-in-1 Dashboard (Suricata IDS/IPS + WAF + Squid Monitor)."
  value       = "http://${module.dashboard.nlb_dns_name}"
}

output "suricata_test_token" {
  description = "Authentication token required to run IDS/IPS tests in the Dashboard UI."
  value       = random_password.suricata_test_token.result
  sensitive   = true
}

output "suricata_log_group_name" {
  description = "CloudWatch Log Group receiving Suricata eve.json alerts and drops."
  value       = module.inspection.suricata_log_group_name
}

output "gwlb_arn" {
  description = "Gateway Load Balancer ARN in the Inspection VPC."
  value       = module.inspection.gwlb_arn
}

output "regional_nat_gateway_id" {
  description = "Regional NAT Gateway ID in the Inspection VPC (null in zonal mode)."
  value       = module.inspection.regional_nat_gateway_id
}

output "ssm_session_commands" {
  description = "SSM Session Manager commands for Dashboard, Counting, Squid, and Suricata."
  value = {
    dashboard = "aws ssm start-session --target ${module.dashboard.instance_id} --region ${var.aws_region} --profile ${var.aws_profile}"
    counting  = "aws ssm start-session --target ${module.counting.instance_id} --region ${var.aws_region} --profile ${var.aws_profile}"
    squid     = "aws ssm start-session --target ${module.squid.instance_id} --region ${var.aws_region} --profile ${var.aws_profile}"
    suricata  = { for k, id in module.inspection.suricata_instance_ids : k => "aws ssm start-session --target ${id} --region ${var.aws_region} --profile ${var.aws_profile}" }
  }
}

output "testing_commands" {
  description = "Optional CLI commands for verifying direct bypass block and Suricata logs."
  value = {
    direct_bypass_blocked = "curl -sI --noproxy '*' --max-time 5 https://github.com || echo DIRECT_EGRESS_BLOCKED"
    suricata_eve_tail     = "sudo tail -f /var/log/suricata/eve.json"
  }
}
