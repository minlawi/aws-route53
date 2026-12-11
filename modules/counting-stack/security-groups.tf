#==============================================================================
# Security groups use standalone aws_vpc_security_group_ingress_rule and
# aws_vpc_security_group_egress_rule resources (no inline blocks).
#==============================================================================

#------------------------------------------------------------------------------
# Counting Internal ALB SG
#------------------------------------------------------------------------------
resource "aws_security_group" "alb" {
  name_prefix = "${var.name}-alb-"
  description = "Counting internal ALB"
  vpc_id      = aws_vpc.this.id

  tags = { Name = "${var.name}-alb-sg" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_from_clients" {
  for_each = toset(var.allowed_ingress_cidrs)

  security_group_id = aws_security_group.alb.id
  description       = "Counting service from allowed CIDRs via TGW"
  ip_protocol       = "tcp"
  from_port         = var.app_port
  to_port           = var.app_port
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_egress_rule" "alb_to_app" {
  security_group_id            = aws_security_group.alb.id
  description                  = "Counting app port"
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  cidr_ipv4                    = var.strict_sg_references ? null : var.vpc_cidr
  referenced_security_group_id = var.strict_sg_references ? aws_security_group.app.id : null
}

#------------------------------------------------------------------------------
# Counting App SG
#------------------------------------------------------------------------------
resource "aws_security_group" "app" {
  name_prefix = "${var.name}-app-"
  description = "Counting application instance"
  vpc_id      = aws_vpc.this.id

  tags = { Name = "${var.name}-app-sg" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "app_from_vpc" {
  security_group_id            = aws_security_group.app.id
  description                  = var.strict_sg_references ? "Counting app from Counting ALB SG" : "Counting app from Counting VPC (ALB)"
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  cidr_ipv4                    = var.strict_sg_references ? null : var.vpc_cidr
  referenced_security_group_id = var.strict_sg_references ? aws_security_group.alb.id : null
}

resource "aws_vpc_security_group_egress_rule" "app_all" {
  count = var.allow_all_egress ? 1 : 0

  security_group_id = aws_security_group.app.id
  description       = "All outbound"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "app_custom" {
  for_each = var.custom_egress_rules

  security_group_id = aws_security_group.app.id
  description       = each.value.description
  ip_protocol       = each.value.ip_protocol
  from_port         = each.value.from_port
  to_port           = each.value.to_port
  cidr_ipv4         = each.value.cidr_ipv4
}
