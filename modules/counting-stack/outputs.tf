output "vpc_id" {
  description = "Counting VPC ID."
  value       = aws_vpc.this.id
}

output "vpc_cidr" {
  description = "Counting VPC CIDR."
  value       = aws_vpc.this.cidr_block
}

output "private_subnet_ids" {
  description = "Counting private subnet IDs."
  value       = [for s in aws_subnet.private : s.id]
}

output "private_route_table_id" {
  description = "Counting private route table ID."
  value       = aws_route_table.private.id
}

output "alb_arn" {
  description = "ARN of the Counting internal ALB."
  value       = aws_lb.alb.arn
}

output "alb_dns_name" {
  description = "DNS name of the Counting internal ALB."
  value       = aws_lb.alb.dns_name
}

output "alb_zone_id" {
  description = "Hosted zone ID of the Counting internal ALB."
  value       = aws_lb.alb.zone_id
}

output "instance_id" {
  description = "EC2 instance ID of the Counting app."
  value       = aws_instance.counting.id
}

output "instance_private_ip" {
  description = "Private IP of the Counting app."
  value       = aws_instance.counting.private_ip
}

output "alb_sg_id" {
  description = "Security group ID of the Counting internal ALB."
  value       = aws_security_group.alb.id
}

output "app_sg_id" {
  description = "Security group ID of the Counting app."
  value       = aws_security_group.app.id
}

output "dynamodb_vpc_endpoint_id" {
  description = "ID of the DynamoDB Gateway VPC Endpoint (null if disabled)."
  value       = var.enable_dynamodb_vpc_endpoint ? aws_vpc_endpoint.dynamodb[0].id : null
}

output "dynamodb_prefix_list_id" {
  description = "Prefix list ID of the DynamoDB Gateway VPC Endpoint (null if disabled)."
  value       = var.enable_dynamodb_vpc_endpoint ? aws_vpc_endpoint.dynamodb[0].prefix_list_id : null
}
