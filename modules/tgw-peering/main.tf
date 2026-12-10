#==============================================================================
# Inter-Region Transit Gateway Peering (encrypted over AWS Global Backbone)
# Static routes only (AWS TGW peering does not support dynamic propagation).
#==============================================================================

resource "aws_ec2_transit_gateway_peering_attachment" "this" {
  provider = aws.primary

  peer_region             = var.secondary_region
  peer_transit_gateway_id = var.secondary_tgw_id
  transit_gateway_id      = var.primary_tgw_id

  tags = { Name = "${var.name}-tgw-peer-${var.primary_region}-to-${var.secondary_region}" }
}

resource "aws_ec2_transit_gateway_peering_attachment_accepter" "this" {
  provider = aws.secondary

  transit_gateway_attachment_id = aws_ec2_transit_gateway_peering_attachment.this.id

  tags = { Name = "${var.name}-tgw-peer-${var.secondary_region}-from-${var.primary_region}" }
}

# Wait briefly after peering acceptance so both regional TGW control planes
# report the peering attachment as 'available' before RT association & routing.
resource "time_sleep" "peering_ready" {
  create_duration  = "20s"
  destroy_duration = "15s"

  depends_on = [aws_ec2_transit_gateway_peering_attachment_accepter.this]
}

resource "aws_ec2_transit_gateway_route_table_association" "primary" {
  provider = aws.primary

  transit_gateway_attachment_id  = aws_ec2_transit_gateway_peering_attachment.this.id
  transit_gateway_route_table_id = var.primary_tgw_route_table_id

  depends_on = [time_sleep.peering_ready]
}

resource "aws_ec2_transit_gateway_route_table_association" "secondary" {
  provider = aws.secondary

  transit_gateway_attachment_id  = aws_ec2_transit_gateway_peering_attachment_accepter.this.id
  transit_gateway_route_table_id = var.secondary_tgw_route_table_id

  depends_on = [time_sleep.peering_ready]
}

resource "aws_ec2_transit_gateway_route" "primary_peering" {
  provider = aws.primary
  for_each = toset(var.primary_peering_cidrs)

  destination_cidr_block         = each.value
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_peering_attachment.this.id
  transit_gateway_route_table_id = var.primary_tgw_route_table_id

  depends_on = [aws_ec2_transit_gateway_route_table_association.primary]
}

resource "aws_ec2_transit_gateway_route" "secondary_peering" {
  provider = aws.secondary
  for_each = toset(var.secondary_peering_cidrs)

  destination_cidr_block         = each.value
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_peering_attachment_accepter.this.id
  transit_gateway_route_table_id = var.secondary_tgw_route_table_id

  depends_on = [aws_ec2_transit_gateway_route_table_association.secondary]
}
