output "peering_attachment_id" {
  description = "Inter-region TGW peering attachment ID (primary side)."
  value       = aws_ec2_transit_gateway_peering_attachment.this.id
}

output "peering_accepter_id" {
  description = "Inter-region TGW peering accepter attachment ID (secondary side)."
  value       = aws_ec2_transit_gateway_peering_attachment_accepter.this.id
}
