output "nlb_arn" {
  description = "ARN of the Squid Internal NLB."
  value       = aws_lb.nlb.arn
}

output "nlb_dns_name" {
  description = "DNS name of the Squid Internal NLB."
  value       = aws_lb.nlb.dns_name
}

output "nlb_zone_id" {
  description = "Hosted zone ID of the Squid Internal NLB."
  value       = aws_lb.nlb.zone_id
}

output "instance_id" {
  description = "EC2 instance ID of the Squid proxy."
  value       = aws_instance.proxy.id
}

output "instance_private_ip" {
  description = "Private IP of the Squid proxy EC2."
  value       = aws_instance.proxy.private_ip
}

output "nlb_sg_id" {
  description = "Security group ID of the Squid Internal NLB."
  value       = aws_security_group.nlb.id
}

output "proxy_sg_id" {
  description = "Security group ID of the Squid proxy EC2."
  value       = aws_security_group.proxy.id
}

output "effective_allowed_domains" {
  description = "List of approved domains configured in Squid."
  value       = local.effective_allowed_domains
}
