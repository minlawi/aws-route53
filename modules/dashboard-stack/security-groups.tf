#==============================================================================
# Security groups use standalone aws_vpc_security_group_ingress_rule and
# aws_vpc_security_group_egress_rule resources (no inline blocks).
#==============================================================================

#------------------------------------------------------------------------------
# Dashboard NLB SG
#------------------------------------------------------------------------------
resource "aws_security_group" "nlb" {
  name_prefix = "${var.name}-dash-nlb-"
  description = "Dashboard public NLB"
  vpc_id      = aws_vpc.this.id

  tags = { Name = "${var.name}-dashboard-nlb-sg" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "nlb_http" {
  for_each = toset(var.nlb_allowed_ingress_cidrs)

  security_group_id = aws_security_group.nlb.id
  description       = "HTTP from allowed CIDRs"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_egress_rule" "nlb_to_alb" {
  security_group_id            = aws_security_group.nlb.id
  description                  = "HTTP to Dashboard internal ALB"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  cidr_ipv4                    = var.strict_sg_references ? null : var.vpc_cidr
  referenced_security_group_id = var.strict_sg_references ? aws_security_group.alb.id : null
}

#------------------------------------------------------------------------------
# Dashboard Internal ALB SG
#------------------------------------------------------------------------------
resource "aws_security_group" "alb" {
  name_prefix = "${var.name}-dash-alb-"
  description = "Dashboard internal ALB"
  vpc_id      = aws_vpc.this.id

  tags = { Name = "${var.name}-dashboard-alb-sg" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_from_nlb" {
  security_group_id            = aws_security_group.alb.id
  description                  = "HTTP from Dashboard NLB"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.nlb.id
}

resource "aws_vpc_security_group_egress_rule" "alb_to_app" {
  security_group_id            = aws_security_group.alb.id
  description                  = "Dashboard app port"
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  cidr_ipv4                    = var.strict_sg_references ? null : var.vpc_cidr
  referenced_security_group_id = var.strict_sg_references ? aws_security_group.app.id : null
}

#------------------------------------------------------------------------------
# Dashboard App SG
#------------------------------------------------------------------------------
resource "aws_security_group" "app" {
  name_prefix = "${var.name}-dash-app-"
  description = "Dashboard application instance"
  vpc_id      = aws_vpc.this.id

  tags = { Name = "${var.name}-dashboard-app-sg" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "app_from_vpc" {
  security_group_id            = aws_security_group.app.id
  description                  = var.strict_sg_references ? "Dashboard app from Dashboard ALB SG" : "Dashboard app from Dashboard VPC (ALB)"
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  cidr_ipv4                    = var.strict_sg_references ? null : var.vpc_cidr
  referenced_security_group_id = var.strict_sg_references ? aws_security_group.alb.id : null
}

resource "aws_vpc_security_group_egress_rule" "app_to_upstream" {
  for_each = toset(var.upstream_cidrs)

  security_group_id = aws_security_group.app.id
  description       = "Upstream service via TGW"
  ip_protocol       = "tcp"
  from_port         = var.upstream_port
  to_port           = var.upstream_port
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_egress_rule" "app_https" {
  count = var.allow_direct_https_egress ? 1 : 0

  security_group_id = aws_security_group.app.id
  description       = "HTTPS egress via NAT (bootstrap, package repos, SSM)"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}
