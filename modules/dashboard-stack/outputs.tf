output "vpc_id" {
  description = "Dashboard VPC ID."
  value       = aws_vpc.this.id
}

output "vpc_cidr" {
  description = "Dashboard VPC CIDR."
  value       = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  description = "Dashboard public subnet IDs."
  value       = [for s in aws_subnet.public : s.id]
}

output "private_subnet_ids" {
  description = "Dashboard private subnet IDs."
  value       = [for s in aws_subnet.private : s.id]
}

output "public_route_table_id" {
  description = "Dashboard public route table ID."
  value       = aws_route_table.public.id
}

output "private_route_table_id" {
  description = "Dashboard private route table ID."
  value       = aws_route_table.private.id
}

output "nat_gateway_id" {
  description = "NAT Gateway ID (null when enable_nat_gateway is false)."
  value       = try(aws_nat_gateway.this[0].id, null)
}

output "nat_gateway_public_ip" {
  description = "Public IP of the Dashboard NAT Gateway (null when enable_nat_gateway is false)."
  value       = try(aws_eip.nat[0].public_ip, null)
}

output "igw_id" {
  description = "Internet Gateway ID of the Dashboard VPC."
  value       = aws_internet_gateway.this.id
}

output "public_subnets_by_az" {
  description = "Map of Availability Zone to Dashboard public subnet id and cidr_block."
  value = {
    for cidr, s in aws_subnet.public : s.availability_zone => {
      id         = s.id
      cidr_block = s.cidr_block
    }
  }
}

output "private_subnets_by_az" {
  description = "Map of Availability Zone to Dashboard private subnet id and cidr_block."
  value = {
    for cidr, s in aws_subnet.private : s.availability_zone => {
      id         = s.id
      cidr_block = s.cidr_block
    }
  }
}

output "nlb_arn" {
  description = "ARN of the public NLB."
  value       = aws_lb.nlb.arn
}

output "nlb_dns_name" {
  description = "DNS name of the public NLB."
  value       = aws_lb.nlb.dns_name
}

output "nlb_zone_id" {
  description = "Hosted zone ID of the public NLB."
  value       = aws_lb.nlb.zone_id
}

output "alb_arn" {
  description = "ARN of the Dashboard internal ALB (used for WAF attachment)."
  value       = aws_lb.alb.arn
}

output "alb_dns_name" {
  description = "DNS name of the Dashboard internal ALB."
  value       = aws_lb.alb.dns_name
}

output "alb_zone_id" {
  description = "Hosted zone ID of the Dashboard internal ALB."
  value       = aws_lb.alb.zone_id
}

output "instance_id" {
  description = "EC2 instance ID of the Dashboard app."
  value       = aws_instance.dashboard.id
}

output "instance_private_ip" {
  description = "Private IP of the Dashboard app."
  value       = aws_instance.dashboard.private_ip
}

output "dashboard_app_sg_id" {
  description = "Security group ID of the Dashboard app."
  value       = aws_security_group.app.id
}
