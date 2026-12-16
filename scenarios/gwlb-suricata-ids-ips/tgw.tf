#------------------------------------------------------------------------------
# Transit Gateway (2 Route Tables + Inspection Appliance Mode = Full Symmetry)
#------------------------------------------------------------------------------
resource "aws_ec2_transit_gateway" "this" {
  description                     = "${local.name} TGW with Inspection Appliance Mode"
  amazon_side_asn                 = var.tgw_amazon_side_asn
  default_route_table_association = "disable"
  default_route_table_propagation = "disable"
  auto_accept_shared_attachments  = "disable"
  dns_support                     = "enable"
  vpn_ecmp_support                = "enable"

  tags = { Name = "${local.name}-tgw" }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "dashboard" {
  transit_gateway_id = aws_ec2_transit_gateway.this.id
  vpc_id             = module.dashboard.vpc_id
  subnet_ids         = module.dashboard.private_subnet_ids
  dns_support        = "enable"

  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false

  tags = { Name = "${local.name}-tgw-attach-dashboard" }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "counting" {
  transit_gateway_id = aws_ec2_transit_gateway.this.id
  vpc_id             = module.counting.vpc_id
  subnet_ids         = module.counting.private_subnet_ids
  dns_support        = "enable"

  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false

  tags = { Name = "${local.name}-tgw-attach-counting" }
}

# Appliance Mode ensures both directions of every flow stay pinned to the same AZ/GWLBE.
resource "aws_ec2_transit_gateway_vpc_attachment" "inspection" {
  transit_gateway_id     = aws_ec2_transit_gateway.this.id
  vpc_id                 = module.inspection.vpc_id
  subnet_ids             = module.inspection.tgw_attach_subnet_ids
  appliance_mode_support = "enable"
  dns_support            = "enable"

  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false

  tags = { Name = "${local.name}-tgw-attach-inspection" }
}

# Spoke TGW Route Table: Dashboard + Counting -> 0.0.0.0/0 -> Inspection (prevents bypass)
resource "aws_ec2_transit_gateway_route_table" "spoke" {
  transit_gateway_id = aws_ec2_transit_gateway.this.id
  tags               = { Name = "${local.name}-tgw-spoke-rt" }
}

resource "aws_ec2_transit_gateway_route_table_association" "spoke_dashboard" {
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.dashboard.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.spoke.id
}

resource "aws_ec2_transit_gateway_route_table_association" "spoke_counting" {
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.counting.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.spoke.id
}

resource "aws_ec2_transit_gateway_route" "spoke_to_inspection" {
  destination_cidr_block         = "0.0.0.0/0"
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.inspection.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.spoke.id
}

# Inspection TGW Route Table: returns inspected traffic to Dashboard or Counting
resource "aws_ec2_transit_gateway_route_table" "inspection" {
  transit_gateway_id = aws_ec2_transit_gateway.this.id
  tags               = { Name = "${local.name}-tgw-inspection-rt" }
}

resource "aws_ec2_transit_gateway_route_table_association" "inspection" {
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.inspection.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.inspection.id
}

resource "aws_ec2_transit_gateway_route" "inspection_to_dashboard" {
  destination_cidr_block         = var.dashboard_vpc_cidr
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.dashboard.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.inspection.id
}

resource "aws_ec2_transit_gateway_route" "inspection_to_counting" {
  destination_cidr_block         = var.counting_vpc_cidr
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.counting.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.inspection.id
}

#------------------------------------------------------------------------------
# VPC Routes to TGW (Least Privilege)
#------------------------------------------------------------------------------
resource "aws_route" "dashboard_private_to_counting" {
  route_table_id         = module.dashboard.private_route_table_id
  destination_cidr_block = var.counting_vpc_cidr
  transit_gateway_id     = aws_ec2_transit_gateway.this.id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.dashboard]
}

resource "aws_route" "dashboard_private_egress_to_tgw" {
  route_table_id         = module.dashboard.private_route_table_id
  destination_cidr_block = "0.0.0.0/0"
  transit_gateway_id     = aws_ec2_transit_gateway.this.id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.dashboard]
}

# Counting has NO 0.0.0.0/0 route: only 10.10.0.0/16 (Squid + Dashboard) via TGW -> Inspection.
resource "aws_route" "counting_private_to_dashboard" {
  route_table_id         = module.counting.private_route_table_id
  destination_cidr_block = var.dashboard_vpc_cidr
  transit_gateway_id     = aws_ec2_transit_gateway.this.id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.counting]
}

resource "aws_route" "inspection_gwlbe_to_dashboard" {
  for_each = module.inspection.gwlbe_central_route_table_ids

  route_table_id         = each.value
  destination_cidr_block = var.dashboard_vpc_cidr
  transit_gateway_id     = aws_ec2_transit_gateway.this.id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.inspection]
}

resource "aws_route" "inspection_gwlbe_to_counting" {
  for_each = module.inspection.gwlbe_central_route_table_ids

  route_table_id         = each.value
  destination_cidr_block = var.counting_vpc_cidr
  transit_gateway_id     = aws_ec2_transit_gateway.this.id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.inspection]
}
