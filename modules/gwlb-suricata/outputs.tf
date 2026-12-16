output "vpc_id" {
  description = "Inspection VPC ID."
  value       = aws_vpc.this.id
}

output "vpc_cidr" {
  description = "Inspection VPC CIDR."
  value       = aws_vpc.this.cidr_block
}

output "gwlb_arn" {
  description = "Gateway Load Balancer ARN."
  value       = aws_lb.gwlb.arn
}

output "gwlb_service_name" {
  description = "GWLB VPC Endpoint Service name (used by spoke Ingress GWLBEs)."
  value       = aws_vpc_endpoint_service.gwlb.service_name
}

output "tgw_attach_subnet_ids" {
  description = "Inspection VPC TGW attachment subnet IDs (one per AZ)."
  value       = [for k in local.az_keys : aws_subnet.tgw_attach[k].id]
}

output "gwlbe_central_route_table_ids" {
  description = "Map of AZ key to Central GWLBE route table ID (TGW spoke routes added by scenario)."
  value       = { for k in local.az_keys : k => aws_route_table.gwlbe_central[k].id }
}

output "regional_nat_gateway_id" {
  description = "Regional NAT Gateway ID (null when nat_gateway_mode is zonal)."
  value       = try(aws_nat_gateway.regional[0].id, null)
}

output "suricata_log_group_name" {
  description = "CloudWatch Log Group name receiving Suricata eve.json alerts and drops."
  value       = aws_cloudwatch_log_group.suricata.name
}

output "suricata_log_group_arn" {
  description = "CloudWatch Log Group ARN receiving Suricata eve.json alerts and drops."
  value       = aws_cloudwatch_log_group.suricata.arn
}

output "suricata_instance_ids" {
  description = "Map of AZ key to Suricata EC2 instance ID."
  value       = { for k, inst in aws_instance.suricata : k => inst.id }
}
