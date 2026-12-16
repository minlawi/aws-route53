data "aws_region" "current" {}

resource "aws_instance" "counting" {
  ami                    = data.aws_ssm_parameter.al2023_ami.insecure_value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private[var.private_subnet_cidrs[0]].id
  vpc_security_group_ids = [aws_security_group.app.id]
  iam_instance_profile   = var.iam_instance_profile_name
  key_name               = var.key_name

  user_data = (
    var.dynamodb_table_name != null
    ? templatefile("${path.module}/templates/counting-dynamodb-userdata.sh.tftpl", {
      service_name        = "counting-service"
      app_port            = var.app_port
      dynamodb_table_name = var.dynamodb_table_name
      aws_region          = data.aws_region.current.region
      environment         = var.app_environment
    })
    : (
      var.egress_proxy_url != null
      ? replace(templatefile("${path.module}/templates/app-proxy-userdata.sh.tftpl", {
        service_name = "counting-service"
        app_port     = var.app_port
        download_url = var.app_download_url
        proxy_url    = var.egress_proxy_url
        no_proxy     = var.egress_no_proxy
        environment  = var.app_environment
      }), "\r\n", "\n")
      : templatefile("${path.module}/templates/app-userdata.sh.tftpl", {
        service_name = "counting-service"
        app_port     = var.app_port
        download_url = var.app_download_url
        environment  = var.app_environment
      })
    )
  )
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

  tags = { Name = "${var.name}-app" }

  lifecycle {
    ignore_changes = [ami]
  }
}
