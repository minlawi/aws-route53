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

output "counting_alb_dns_names" {
  description = "DNS names of the Counting internal ALBs."
  value = {
    v1_primary   = module.counting_v1.alb_dns_name
    v2_secondary = module.counting_v2.alb_dns_name
  }
}

output "counting_weighted_split" {
  description = "Effective Route 53 weighted traffic split for counting.internal.helloklaus.xyz."
  value = (var.counting_v1_weight + var.counting_v2_weight) > 0 ? {
    "v1 (${var.aws_region})"           = format("%.1f%% (weight %d)", 100 * var.counting_v1_weight / (var.counting_v1_weight + var.counting_v2_weight), var.counting_v1_weight)
    "v2 (${var.secondary_aws_region})" = format("%.1f%% (weight %d)", 100 * var.counting_v2_weight / (var.counting_v1_weight + var.counting_v2_weight), var.counting_v2_weight)
    } : {
    note = "All weights are 0 -> Route 53 routes equally across all records."
  }
}

output "vpc_ids" {
  description = "VPC IDs."
  value = {
    dashboard   = module.dashboard.vpc_id
    counting_v1 = module.counting_v1.vpc_id
    counting_v2 = module.counting_v2.vpc_id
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

output "nat_gateway_public_ip" {
  description = "Public IP used for centralized cross-region egress."
  value       = module.dashboard.nat_gateway_public_ip
}

output "private_zone_id" {
  description = "Route 53 private hosted zone ID."
  value       = aws_route53_zone.internal.zone_id
}

output "ssm_session_commands" {
  description = "Connect to instances with SSM Session Manager."
  value = {
    dashboard   = "aws ssm start-session --region ${var.aws_region} --target ${module.dashboard.instance_id}"
    counting_v1 = "aws ssm start-session --region ${var.aws_region} --target ${module.counting_v1.instance_id}"
    counting_v2 = "aws ssm start-session --region ${var.secondary_aws_region} --target ${module.counting_v2.instance_id}"
  }
}

output "counter_dynamodb_table" {
  description = "DynamoDB Global Table syncing the counter across Regions (null if enable_synced_counter = false)."
  value = var.enable_synced_counter ? {
    table_name      = module.counter_db[0].table_name
    replica_regions = module.counter_db[0].replica_regions
  } : null
}

output "dynamodb_vpc_endpoint_ids" {
  description = "Free DynamoDB Gateway VPC Endpoint IDs in each Counting VPC (null if enable_synced_counter = false)."
  value = var.enable_synced_counter ? {
    v1_primary   = module.counting_v1.dynamodb_vpc_endpoint_id
    v2_secondary = module.counting_v2.dynamodb_vpc_endpoint_id
  } : null
}

output "testing_commands" {
  description = "Ready-to-run SSM commands to stop/start counting-service for failover testing."
  value = {
    stop_counting_v1  = "aws ssm send-command --profile ${var.aws_profile} --region ${var.aws_region} --instance-ids ${module.counting_v1.instance_id} --document-name AWS-RunShellScript --parameters \"commands=sudo systemctl stop counting-service\""
    start_counting_v1 = "aws ssm send-command --profile ${var.aws_profile} --region ${var.aws_region} --instance-ids ${module.counting_v1.instance_id} --document-name AWS-RunShellScript --parameters \"commands=sudo systemctl start counting-service\""
    stop_counting_v2  = "aws ssm send-command --profile ${var.aws_profile} --region ${var.secondary_aws_region} --instance-ids ${module.counting_v2.instance_id} --document-name AWS-RunShellScript --parameters \"commands=sudo systemctl stop counting-service\""
    start_counting_v2 = "aws ssm send-command --profile ${var.aws_profile} --region ${var.secondary_aws_region} --instance-ids ${module.counting_v2.instance_id} --document-name AWS-RunShellScript --parameters \"commands=sudo systemctl start counting-service\""
  }
}
