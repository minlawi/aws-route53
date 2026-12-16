data "aws_region" "current" {}

data "aws_ssm_parameter" "al2023_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

locals {
  region = data.aws_region.current.region

  ssm_domains = var.allow_ssm_endpoints ? [
    "ssm.${local.region}.amazonaws.com",
    "ssmmessages.${local.region}.amazonaws.com",
    "ec2messages.${local.region}.amazonaws.com",
  ] : []

  effective_allowed_domains = distinct(concat(var.allowed_domains, local.ssm_domains))
}

#------------------------------------------------------------------------------
# Security Groups (Standalone rules; strict SG-to-SG references)
#------------------------------------------------------------------------------
resource "aws_security_group" "nlb" {
  name_prefix = "${var.name}-proxy-nlb-"
  description = "Squid internal NLB"
  vpc_id      = var.vpc_id

  tags = { Name = "${var.name}-proxy-nlb-sg" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "nlb_from_clients" {
  for_each = toset(var.allowed_client_cidrs)

  security_group_id = aws_security_group.nlb.id
  description       = "Squid proxy port from allowed client CIDR"
  ip_protocol       = "tcp"
  from_port         = var.proxy_port
  to_port           = var.proxy_port
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_egress_rule" "nlb_to_proxy" {
  security_group_id            = aws_security_group.nlb.id
  description                  = "Squid proxy port to Squid EC2 SG"
  ip_protocol                  = "tcp"
  from_port                    = var.proxy_port
  to_port                      = var.proxy_port
  referenced_security_group_id = aws_security_group.proxy.id
}

resource "aws_security_group" "proxy" {
  name_prefix = "${var.name}-proxy-ec2-"
  description = "Squid forward proxy EC2 instance"
  vpc_id      = var.vpc_id

  tags = { Name = "${var.name}-proxy-ec2-sg" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "proxy_from_nlb" {
  security_group_id            = aws_security_group.proxy.id
  description                  = "Squid proxy port from Internal NLB SG (covers data + health checks)"
  ip_protocol                  = "tcp"
  from_port                    = var.proxy_port
  to_port                      = var.proxy_port
  referenced_security_group_id = aws_security_group.nlb.id
}

resource "aws_vpc_security_group_egress_rule" "proxy_https" {
  security_group_id = aws_security_group.proxy.id
  description       = "Outbound HTTPS for Squid allowlisted domains and SSM"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "proxy_http" {
  security_group_id = aws_security_group.proxy.id
  description       = "Outbound HTTP for Squid allowlisted domains"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

#------------------------------------------------------------------------------
# Internal NLB -> Squid Proxy EC2
#------------------------------------------------------------------------------
resource "aws_lb" "nlb" {
  name                             = "${var.name}-proxy-nlb"
  internal                         = true
  load_balancer_type               = "network"
  security_groups                  = [aws_security_group.nlb.id]
  subnets                          = var.subnet_ids
  enable_cross_zone_load_balancing = true
  enable_deletion_protection       = var.enable_deletion_protection

  tags = { Name = "${var.name}-proxy-nlb" }
}

resource "aws_lb_target_group" "proxy" {
  name                 = "${var.name}-proxy-tg"
  target_type          = "instance"
  port                 = var.proxy_port
  protocol             = "TCP"
  vpc_id               = var.vpc_id
  deregistration_delay = 15
  preserve_client_ip   = true

  health_check {
    enabled             = true
    protocol            = "TCP"
    port                = "traffic-port"
    interval            = 10
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = { Name = "${var.name}-proxy-tg" }
}

resource "aws_lb_target_group_attachment" "proxy" {
  target_group_arn = aws_lb_target_group.proxy.arn
  target_id        = aws_instance.proxy.id
  port             = var.proxy_port
}

resource "aws_lb_listener" "proxy_tcp" {
  load_balancer_arn = aws_lb.nlb.arn
  port              = var.proxy_port
  protocol          = "TCP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.proxy.arn
  }
}

#------------------------------------------------------------------------------
# Squid Forward Proxy EC2 (Amazon Linux 2023)
#------------------------------------------------------------------------------
resource "aws_instance" "proxy" {
  ami                    = data.aws_ssm_parameter.al2023_ami.insecure_value
  instance_type          = var.instance_type
  subnet_id              = var.subnet_ids[0]
  vpc_security_group_ids = [aws_security_group.proxy.id]
  iam_instance_profile   = var.iam_instance_profile_name
  key_name               = var.key_name

  user_data = replace(templatefile("${path.module}/templates/squid-userdata.sh.tftpl", {
    proxy_port             = var.proxy_port
    allowed_client_cidrs   = var.allowed_client_cidrs
    allowed_domains        = local.effective_allowed_domains
    allowed_domain_regexes = var.allowed_domain_regexes
    enable_stats_api       = var.enable_stats_api
    stats_port             = var.stats_port
  }), "\r\n", "\n")
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_size
    encrypted             = true
    delete_on_termination = true
  }

  tags = { Name = "${var.name}-squid-proxy" }

  lifecycle {
    ignore_changes = [ami]
  }
}
