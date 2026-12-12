#==============================================================================
# Public NLB (TCP/80) -> ALB-type TG -> Internal ALB (HTTP/80) -> App EC2
#==============================================================================

resource "aws_lb" "alb" {
  name                       = "${var.name}-dash-alb"
  internal                   = true
  load_balancer_type         = "application"
  security_groups            = [aws_security_group.alb.id]
  subnets                    = [for s in aws_subnet.private : s.id]
  drop_invalid_header_fields = true
  enable_deletion_protection = var.enable_deletion_protection

  tags = { Name = "${var.name}-dashboard-alb" }
}

resource "aws_lb_target_group" "app" {
  name                 = "${var.name}-dash-app-tg"
  target_type          = "instance"
  port                 = var.app_port
  protocol             = "HTTP"
  vpc_id               = aws_vpc.this.id
  deregistration_delay = 30

  health_check {
    enabled             = true
    protocol            = "HTTP"
    port                = "traffic-port"
    path                = (var.use_region_info_page || var.enable_waf_monitor) ? "/health" : "/"
    matcher             = "200-399"
    interval            = var.health_check_interval
    timeout             = var.health_check_timeout
    healthy_threshold   = var.health_check_healthy_threshold
    unhealthy_threshold = var.health_check_unhealthy_threshold
  }

  tags = { Name = "${var.name}-dashboard-app-tg" }
}

resource "aws_lb_target_group_attachment" "app" {
  target_group_arn = aws_lb_target_group.app.arn
  target_id        = aws_instance.dashboard.id
  port             = var.app_port
}

resource "aws_lb_listener" "alb_http" {
  load_balancer_arn = aws_lb.alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}

#------------------------------------------------------------------------------
# Public NLB
#------------------------------------------------------------------------------
resource "aws_lb" "nlb" {
  name                             = "${var.name}-dash-nlb"
  internal                         = false
  load_balancer_type               = "network"
  security_groups                  = [aws_security_group.nlb.id]
  subnets                          = [for s in aws_subnet.public : s.id]
  enable_cross_zone_load_balancing = true
  enable_deletion_protection       = var.enable_deletion_protection

  tags = { Name = "${var.name}-dashboard-nlb" }

  depends_on = [aws_internet_gateway.this]
}

resource "aws_lb_target_group" "alb" {
  name        = "${var.name}-dash-alb-tg"
  target_type = "alb"
  port        = 80
  protocol    = "TCP"
  vpc_id      = aws_vpc.this.id

  # Default is 300s; the ALB stays "draining" (and its listener cannot be
  # deleted) until deregistration completes, which breaks terraform destroy.
  deregistration_delay = 0

  health_check {
    enabled             = true
    protocol            = "HTTP"
    port                = "traffic-port"
    path                = (var.use_region_info_page || var.enable_waf_monitor) ? "/health" : "/"
    matcher             = "200-399"
    interval            = var.health_check_interval
    timeout             = var.health_check_timeout
    healthy_threshold   = var.health_check_healthy_threshold
    unhealthy_threshold = var.health_check_unhealthy_threshold
  }

  tags = { Name = "${var.name}-dashboard-alb-tg" }
}

resource "aws_lb_target_group_attachment" "alb" {
  target_group_arn = aws_lb_target_group.alb.arn
  target_id        = aws_lb.alb.arn
  port             = 80

  # Create: listener -> wait -> attachment.
  # Destroy: attachment -> wait 30s (deregistration finishes) -> listener.
  depends_on = [time_sleep.alb_deregistration]
}

resource "time_sleep" "alb_deregistration" {
  destroy_duration = "30s"

  depends_on = [aws_lb_listener.alb_http]
}

resource "aws_lb_listener" "nlb_tcp" {
  load_balancer_arn = aws_lb.nlb.arn
  port              = 80
  protocol          = "TCP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.alb.arn
  }
}
