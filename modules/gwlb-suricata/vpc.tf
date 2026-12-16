data "aws_availability_zones" "available" {
  state = "available"

  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

locals {
  az_keys = [for i in range(var.az_count) : "az_${i}"]
  az_map = {
    for i in range(var.az_count) : "az_${i}" => {
      index              = i
      az                 = element(data.aws_availability_zones.available.names, i)
      gwlbe_central_cidr = var.gwlbe_central_subnet_cidrs[i]
      tgw_attach_cidr    = var.tgw_attach_subnet_cidrs[i]
      appliance_cidr     = var.appliance_subnet_cidrs[i]
      zonal_nat_cidr     = var.zonal_nat_public_subnet_cidrs[i]
    }
  }

  tgw_spoke_routes = merge([
    for az_key, cfg in local.az_map : {
      for cidr in var.spoke_vpc_cidrs :
      "${az_key}:${cidr}" => {
        az_key = az_key
        cidr   = cidr
      }
    }
  ]...)

  zonal_nat_spoke_routes = var.nat_gateway_mode == "zonal" ? local.tgw_spoke_routes : {}
}

#------------------------------------------------------------------------------
# Inspection VPC & Internet Gateway
#------------------------------------------------------------------------------
resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.name}-inspection-vpc" }
}

resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-inspection-default-sg-do-not-use" }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-inspection-igw" }
}

#------------------------------------------------------------------------------
# Per-AZ Subnets (GWLBE /28, TGW Attachment /28, Appliance /26)
#------------------------------------------------------------------------------
resource "aws_subnet" "gwlbe_central" {
  for_each = local.az_map

  vpc_id            = aws_vpc.this.id
  cidr_block        = each.value.gwlbe_central_cidr
  availability_zone = each.value.az

  tags = {
    Name = "${var.name}-gwlbe-central-${each.value.az}"
    Tier = "inspection-gwlbe"
  }
}

resource "aws_subnet" "tgw_attach" {
  for_each = local.az_map

  vpc_id            = aws_vpc.this.id
  cidr_block        = each.value.tgw_attach_cidr
  availability_zone = each.value.az

  tags = {
    Name = "${var.name}-tgw-attach-${each.value.az}"
    Tier = "inspection-tgw"
  }
}

resource "aws_subnet" "appliance" {
  for_each = local.az_map

  vpc_id            = aws_vpc.this.id
  cidr_block        = each.value.appliance_cidr
  availability_zone = each.value.az

  tags = {
    Name = "${var.name}-appliance-${each.value.az}"
    Tier = "inspection-appliance"
  }
}

resource "aws_subnet" "zonal_nat_public" {
  for_each = var.nat_gateway_mode == "zonal" ? local.az_map : {}

  vpc_id                  = aws_vpc.this.id
  cidr_block              = each.value.zonal_nat_cidr
  availability_zone       = each.value.az
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.name}-nat-public-${each.value.az}"
    Tier = "public"
  }
}

#------------------------------------------------------------------------------
# NAT Gateway (Option 2: Regional NAT GW default, or Zonal NAT GW per AZ)
#------------------------------------------------------------------------------
resource "aws_nat_gateway" "regional" {
  count = var.nat_gateway_mode == "regional" ? 1 : 0

  vpc_id            = aws_vpc.this.id
  availability_mode = "regional"

  tags = { Name = "${var.name}-regional-nat" }

  depends_on = [aws_internet_gateway.this]
}

# Return traffic from Regional NAT GW -> GWLBE-Central (az_0) for symmetry.
resource "aws_route" "regional_nat_return" {
  for_each = var.nat_gateway_mode == "regional" ? toset(var.spoke_vpc_cidrs) : toset([])

  route_table_id         = aws_nat_gateway.regional[0].route_table_id
  destination_cidr_block = each.value
  vpc_endpoint_id        = aws_vpc_endpoint.gwlbe_central["az_0"].id
}

resource "aws_eip" "zonal_nat" {
  for_each = var.nat_gateway_mode == "zonal" ? local.az_map : {}

  domain = "vpc"
  tags   = { Name = "${var.name}-zonal-nat-eip-${each.value.az}" }

  depends_on = [aws_internet_gateway.this]
}

resource "aws_nat_gateway" "zonal" {
  for_each = var.nat_gateway_mode == "zonal" ? local.az_map : {}

  allocation_id = aws_eip.zonal_nat[each.key].id
  subnet_id     = aws_subnet.zonal_nat_public[each.key].id

  tags = { Name = "${var.name}-zonal-nat-${each.value.az}" }

  depends_on = [aws_internet_gateway.this]
}

resource "aws_route_table" "zonal_nat_public" {
  for_each = var.nat_gateway_mode == "zonal" ? local.az_map : {}

  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-zonal-nat-rt-${each.value.az}" }
}

resource "aws_route" "zonal_nat_internet" {
  for_each = var.nat_gateway_mode == "zonal" ? local.az_map : {}

  route_table_id         = aws_route_table.zonal_nat_public[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route" "zonal_nat_return" {
  for_each = local.zonal_nat_spoke_routes

  route_table_id         = aws_route_table.zonal_nat_public[each.value.az_key].id
  destination_cidr_block = each.value.cidr
  vpc_endpoint_id        = aws_vpc_endpoint.gwlbe_central[each.value.az_key].id
}

resource "aws_route_table_association" "zonal_nat_public" {
  for_each = var.nat_gateway_mode == "zonal" ? local.az_map : {}

  subnet_id      = aws_subnet.zonal_nat_public[each.key].id
  route_table_id = aws_route_table.zonal_nat_public[each.key].id
}

#------------------------------------------------------------------------------
# Per-AZ Route Tables: TGW Attachment -> Central GWLBE -> NAT / TGW
#------------------------------------------------------------------------------
resource "aws_route_table" "tgw_attach" {
  for_each = local.az_map

  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-tgw-attach-rt-${each.value.az}" }
}

resource "aws_route" "tgw_attach_east_west" {
  for_each = local.tgw_spoke_routes

  route_table_id         = aws_route_table.tgw_attach[each.value.az_key].id
  destination_cidr_block = each.value.cidr
  vpc_endpoint_id        = aws_vpc_endpoint.gwlbe_central[each.value.az_key].id
}

# In regional NAT mode, egress routes via az_0 GWLBE to match Regional NAT GW return route symmetry.
resource "aws_route" "tgw_attach_egress" {
  for_each = local.az_map

  route_table_id         = aws_route_table.tgw_attach[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  vpc_endpoint_id        = var.nat_gateway_mode == "regional" ? aws_vpc_endpoint.gwlbe_central["az_0"].id : aws_vpc_endpoint.gwlbe_central[each.key].id
}

resource "aws_route_table_association" "tgw_attach" {
  for_each = local.az_map

  subnet_id      = aws_subnet.tgw_attach[each.key].id
  route_table_id = aws_route_table.tgw_attach[each.key].id
}

resource "aws_route_table" "gwlbe_central" {
  for_each = local.az_map

  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-gwlbe-central-rt-${each.value.az}" }
}

resource "aws_route" "gwlbe_central_egress" {
  for_each = local.az_map

  route_table_id         = aws_route_table.gwlbe_central[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = var.nat_gateway_mode == "regional" ? aws_nat_gateway.regional[0].id : aws_nat_gateway.zonal[each.key].id
}

resource "aws_route_table_association" "gwlbe_central" {
  for_each = local.az_map

  subnet_id      = aws_subnet.gwlbe_central[each.key].id
  route_table_id = aws_route_table.gwlbe_central[each.key].id
}

resource "aws_route_table" "appliance" {
  for_each = local.az_map

  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-appliance-rt-${each.value.az}" }
}

resource "aws_route" "appliance_egress" {
  for_each = local.az_map

  route_table_id         = aws_route_table.appliance[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = var.nat_gateway_mode == "regional" ? aws_nat_gateway.regional[0].id : aws_nat_gateway.zonal[each.key].id
}

resource "aws_route_table_association" "appliance" {
  for_each = local.az_map

  subnet_id      = aws_subnet.appliance[each.key].id
  route_table_id = aws_route_table.appliance[each.key].id
}

#------------------------------------------------------------------------------
# Least-Privilege Network ACLs (Appliance & GWLBE subnets)
#------------------------------------------------------------------------------
resource "aws_network_acl" "appliance" {
  vpc_id     = aws_vpc.this.id
  subnet_ids = [for s in aws_subnet.appliance : s.id]
  tags       = { Name = "${var.name}-appliance-nacl" }

  # Inbound: GENEVE (UDP/6081) and GWLB HTTP health check (TCP/80) from Inspection VPC only
  ingress {
    rule_no    = 100
    protocol   = "udp"
    action     = "allow"
    cidr_block = var.vpc_cidr
    from_port  = 6081
    to_port    = 6081
  }
  ingress {
    rule_no    = 110
    protocol   = "tcp"
    action     = "allow"
    cidr_block = var.vpc_cidr
    from_port  = 80
    to_port    = 80
  }
  # Inbound: Ephemeral return traffic for apt/SSM/CloudWatch Logs over HTTPS/HTTP
  ingress {
    rule_no    = 120
    protocol   = "tcp"
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 1024
    to_port    = 65535
  }

  # Outbound: GENEVE return to Inspection VPC (port 6081 + GWLB ephemeral ports) + HTTPS/HTTP + ephemeral responses
  egress {
    rule_no    = 100
    protocol   = "udp"
    action     = "allow"
    cidr_block = var.vpc_cidr
    from_port  = 6081
    to_port    = 6081
  }
  egress {
    rule_no    = 105
    protocol   = "udp"
    action     = "allow"
    cidr_block = var.vpc_cidr
    from_port  = 1024
    to_port    = 65535
  }
  egress {
    rule_no    = 110
    protocol   = "tcp"
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 443
    to_port    = 443
  }
  egress {
    rule_no    = 120
    protocol   = "tcp"
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 80
    to_port    = 80
  }
  egress {
    rule_no    = 130
    protocol   = "tcp"
    action     = "allow"
    cidr_block = var.vpc_cidr
    from_port  = 1024
    to_port    = 65535
  }
}
