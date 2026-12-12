resource "aws_instance" "dashboard" {
  ami                    = data.aws_ssm_parameter.al2023_ami.insecure_value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private[var.private_subnet_cidrs[0]].id
  vpc_security_group_ids = [aws_security_group.app.id]
  iam_instance_profile   = var.iam_instance_profile_name
  key_name               = var.key_name

  user_data = var.use_region_info_page ? templatefile("${path.module}/templates/region-info-userdata.sh.tftpl", {
    service_name = "dashboard-service"
    app_port     = var.app_port
    region_label = var.region_label
    environment  = var.app_environment
    }) : templatefile("${path.module}/templates/app-userdata.sh.tftpl", {
    service_name = "dashboard-service"
    app_port     = var.app_port
    download_url = var.app_download_url
    environment  = var.app_environment
  })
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

  tags = { Name = "${var.name}-dashboard-app" }

  # Ensure outbound internet (NAT) exists before bootstrap runs.
  depends_on = [aws_route.private_internet]

  lifecycle {
    ignore_changes = [ami]
  }
}
