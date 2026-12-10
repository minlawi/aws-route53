output "tgw_id" {
  description = "Transit Gateway ID."
  value       = aws_ec2_transit_gateway.this.id
}

output "tgw_arn" {
  description = "Transit Gateway ARN."
  value       = aws_ec2_transit_gateway.this.arn
}

output "route_table_id" {
  description = "Custom Transit Gateway route table ID."
  value       = aws_ec2_transit_gateway_route_table.this.id
}

output "vpc_attachment_ids" {
  description = "Map of VPC attachment IDs keyed by attachment key."
  value       = { for k, v in aws_ec2_transit_gateway_vpc_attachment.this : k => v.id }
}
