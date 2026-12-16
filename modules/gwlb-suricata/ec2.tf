data "aws_region" "current" {}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

locals {
  suricata_az_map = {
    for i in range(min(var.suricata_az_count, var.az_count)) : "az_${i}" => local.az_map["az_${i}"]
  }
  appliance_cidrs_active = [for i in range(var.az_count) : var.appliance_subnet_cidrs[i]]
}

#------------------------------------------------------------------------------
# CloudWatch Log Group for Suricata eve.json
#------------------------------------------------------------------------------
resource "aws_cloudwatch_log_group" "suricata" {
  name              = "aws-suricata-logs-${var.name}"
  retention_in_days = var.log_retention_days

  tags = { Name = "aws-suricata-logs-${var.name}" }
}

#------------------------------------------------------------------------------
# Least-Privilege Security Group for Suricata Appliance
#------------------------------------------------------------------------------
resource "aws_security_group" "suricata" {
  name_prefix = "${var.name}-suricata-"
  description = "Suricata GWLB inspection appliance (GENEVE UDP/6081 + HTTP/80 health check)"
  vpc_id      = aws_vpc.this.id

  tags = { Name = "${var.name}-suricata-sg" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "suricata_geneve_in" {
  for_each = toset(local.appliance_cidrs_active)

  security_group_id = aws_security_group.suricata.id
  description       = "GENEVE UDP/6081 from GWLB in appliance subnet ${each.value}"
  ip_protocol       = "udp"
  from_port         = 6081
  to_port           = 6081
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_ingress_rule" "suricata_health_in" {
  for_each = toset(local.appliance_cidrs_active)

  security_group_id = aws_security_group.suricata.id
  description       = "GWLB HTTP/80 health check from appliance subnet ${each.value}"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_egress_rule" "suricata_geneve_out" {
  for_each = toset(local.appliance_cidrs_active)

  security_group_id = aws_security_group.suricata.id
  description       = "GENEVE UDP/6081 return to GWLB in appliance subnet ${each.value}"
  ip_protocol       = "udp"
  from_port         = 6081
  to_port           = 6081
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_egress_rule" "suricata_https_out" {
  security_group_id = aws_security_group.suricata.id
  description       = "Outbound HTTPS for Ubuntu apt, AWS SSM, and CloudWatch Logs"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "suricata_http_out" {
  security_group_id = aws_security_group.suricata.id
  description       = "Outbound HTTP for Ubuntu apt mirrors"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

#------------------------------------------------------------------------------
# Ubuntu Suricata EC2 Instances (NFQUEUE + GENEVE Reflector, NO gwlbtun)
#------------------------------------------------------------------------------
resource "aws_instance" "suricata" {
  for_each = local.suricata_az_map

  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.appliance[each.key].id
  vpc_security_group_ids = [aws_security_group.suricata.id]
  iam_instance_profile   = var.iam_instance_profile_name
  key_name               = var.key_name
  source_dest_check      = false

  user_data_base64 = base64gzip(replace(templatefile("${path.module}/templates/suricata-userdata.sh.tftpl", {
    aws_region     = data.aws_region.current.region
    log_group_name = aws_cloudwatch_log_group.suricata.name
  }), "\r\n", "\n"))
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_size
    encrypted             = true
    delete_on_termination = true
  }

  tags = { Name = "${var.name}-suricata-${each.value.az}" }

  depends_on = [aws_route.appliance_egress]

  lifecycle {
    ignore_changes = [ami]
  }
}

resource "aws_lb_target_group_attachment" "suricata" {
  for_each = aws_instance.suricata

  target_group_arn = aws_lb_target_group.suricata.arn
  target_id        = each.value.id
  port             = 6081
}
