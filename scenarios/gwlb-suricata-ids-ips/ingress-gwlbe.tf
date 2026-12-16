#------------------------------------------------------------------------------
# Per-AZ Ingress GWLBE Subnets (/28) & Symmetric Edge Routing in Dashboard VPC
#------------------------------------------------------------------------------
data "aws_availability_zones" "available" {
  state = "available"

  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

locals {
  ingress_az_map = {
    for idx, cidr in var.dashboard_gwlbe_ingress_subnet_cidrs :
    element(data.aws_availability_zones.available.names, idx) => {
      gwlbe_cidr  = cidr
      public_cidr = var.dashboard_public_subnet_cidrs[idx]
    }
  }
}

resource "aws_subnet" "dashboard_gwlbe_ingress" {
  for_each = local.ingress_az_map

  vpc_id            = module.dashboard.vpc_id
  cidr_block        = each.value.gwlbe_cidr
  availability_zone = each.key

  tags = {
    Name = "${local.name}-gwlbe-ingress-${each.key}"
    Tier = "ingress-gwlbe"
  }
}

resource "aws_vpc_endpoint" "dashboard_gwlbe_ingress" {
  for_each = local.ingress_az_map

  service_name      = module.inspection.gwlb_service_name
  subnet_ids        = [aws_subnet.dashboard_gwlbe_ingress[each.key].id]
  vpc_endpoint_type = "GatewayLoadBalancer"
  vpc_id            = module.dashboard.vpc_id

  tags = { Name = "${local.name}-gwlbe-ingress-${each.key}" }
}

# IGW Edge Route Table: steers inbound internet traffic for each public subnet -> its AZ's GWLBE
resource "aws_route_table" "dashboard_igw_edge" {
  vpc_id = module.dashboard.vpc_id
  tags   = { Name = "${local.name}-dashboard-igw-edge-rt" }
}

resource "aws_route" "igw_to_gwlbe" {
  for_each = local.ingress_az_map

  route_table_id         = aws_route_table.dashboard_igw_edge.id
  destination_cidr_block = each.value.public_cidr
  vpc_endpoint_id        = aws_vpc_endpoint.dashboard_gwlbe_ingress[each.key].id
}

resource "aws_route_table_association" "dashboard_igw_edge" {
  gateway_id     = module.dashboard.igw_id
  route_table_id = aws_route_table.dashboard_igw_edge.id
}

# Per-AZ Public NLB Subnet Route Tables: return traffic 0.0.0.0/0 -> same AZ's GWLBE
resource "aws_route_table" "dashboard_public_per_az" {
  for_each = local.ingress_az_map

  vpc_id = module.dashboard.vpc_id
  tags   = { Name = "${local.name}-dashboard-public-rt-${each.key}" }
}

resource "aws_route" "dashboard_public_to_gwlbe" {
  for_each = local.ingress_az_map

  route_table_id         = aws_route_table.dashboard_public_per_az[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  vpc_endpoint_id        = aws_vpc_endpoint.dashboard_gwlbe_ingress[each.key].id
}

resource "aws_route_table_association" "dashboard_public_per_az" {
  for_each = local.ingress_az_map

  subnet_id      = module.dashboard.public_subnets_by_az[each.key].id
  route_table_id = aws_route_table.dashboard_public_per_az[each.key].id
}

# Ingress GWLBE Subnet Route Table: 0.0.0.0/0 -> IGW (no loop)
resource "aws_route_table" "dashboard_gwlbe_ingress" {
  vpc_id = module.dashboard.vpc_id
  tags   = { Name = "${local.name}-gwlbe-ingress-rt" }
}

resource "aws_route" "gwlbe_ingress_to_igw" {
  route_table_id         = aws_route_table.dashboard_gwlbe_ingress.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = module.dashboard.igw_id
}

resource "aws_route_table_association" "dashboard_gwlbe_ingress" {
  for_each = aws_subnet.dashboard_gwlbe_ingress

  subnet_id      = each.value.id
  route_table_id = aws_route_table.dashboard_gwlbe_ingress.id
}
