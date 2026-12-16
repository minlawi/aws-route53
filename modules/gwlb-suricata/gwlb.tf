#------------------------------------------------------------------------------
# Gateway Load Balancer & Endpoint Service
#------------------------------------------------------------------------------
resource "aws_lb" "gwlb" {
  name                             = "${var.name}-gwlb"
  load_balancer_type               = "gateway"
  enable_cross_zone_load_balancing = true
  enable_deletion_protection       = var.enable_deletion_protection
  subnets                          = [for k in local.az_keys : aws_subnet.appliance[k].id]

  tags = { Name = "${var.name}-gwlb" }
}

resource "aws_lb_target_group" "suricata" {
  name                 = "${var.name}-suri-tg"
  target_type          = "instance"
  port                 = 6081
  protocol             = "GENEVE"
  vpc_id               = aws_vpc.this.id
  deregistration_delay = 15

  health_check {
    enabled             = true
    protocol            = "HTTP"
    port                = "80"
    path                = "/health"
    interval            = 10
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = { Name = "${var.name}-suri-tg" }
}

resource "aws_lb_listener" "gwlb" {
  load_balancer_arn = aws_lb.gwlb.arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.suricata.arn
  }
}

resource "aws_vpc_endpoint_service" "gwlb" {
  acceptance_required        = false
  gateway_load_balancer_arns = [aws_lb.gwlb.arn]

  tags = { Name = "${var.name}-gwlb-svc" }
}

#------------------------------------------------------------------------------
# Per-AZ Central GWLB Endpoints (/28 subnets in Inspection VPC)
#------------------------------------------------------------------------------
resource "aws_vpc_endpoint" "gwlbe_central" {
  for_each = local.az_map

  service_name      = aws_vpc_endpoint_service.gwlb.service_name
  subnet_ids        = [aws_subnet.gwlbe_central[each.key].id]
  vpc_endpoint_type = "GatewayLoadBalancer"
  vpc_id            = aws_vpc.this.id

  tags = { Name = "${var.name}-gwlbe-central-${each.value.az}" }
}
