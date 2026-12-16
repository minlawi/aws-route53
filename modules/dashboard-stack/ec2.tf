data "aws_region" "current" {}

locals {
  use_waf_monitor                = var.enable_waf_monitor && var.waf_monitor_config != null
  use_waf_squid_monitor          = local.use_waf_monitor && var.squid_stats_url != null
  use_waf_squid_suricata_monitor = local.use_waf_squid_monitor && var.suricata_monitor_config != null
}

resource "aws_instance" "dashboard" {
  ami                    = data.aws_ssm_parameter.al2023_ami.insecure_value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private[var.private_subnet_cidrs[0]].id
  vpc_security_group_ids = [aws_security_group.app.id]
  iam_instance_profile   = var.iam_instance_profile_name
  key_name               = var.key_name

  user_data = local.use_waf_monitor ? null : (
    var.use_region_info_page ? templatefile("${path.module}/templates/region-info-userdata.sh.tftpl", {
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
  )

  user_data_base64 = local.use_waf_squid_suricata_monitor ? base64gzip(replace(templatefile("${path.module}/templates/waf-squid-suricata-monitor-userdata.sh.tftpl", {
    service_name    = "dashboard-service"
    app_port        = var.app_port
    region_label    = var.region_label
    aws_region      = data.aws_region.current.region
    waf_config      = var.waf_monitor_config
    squid_stats_url = var.squid_stats_url
    squid_proxy_url = coalesce(var.squid_proxy_url, "")
    squid_no_proxy  = var.squid_no_proxy
    suricata_config = var.suricata_monitor_config
    environment     = var.app_environment
    }), "\r\n", "\n")) : (
    local.use_waf_squid_monitor ? base64gzip(replace(templatefile("${path.module}/templates/waf-squid-monitor-userdata.sh.tftpl", {
      service_name    = "dashboard-service"
      app_port        = var.app_port
      region_label    = var.region_label
      aws_region      = data.aws_region.current.region
      waf_config      = var.waf_monitor_config
      squid_stats_url = var.squid_stats_url
      squid_proxy_url = coalesce(var.squid_proxy_url, "")
      squid_no_proxy  = var.squid_no_proxy
      environment     = var.app_environment
      }), "\r\n", "\n")) : (
      local.use_waf_monitor ? base64gzip(replace(templatefile("${path.module}/templates/waf-monitor-userdata.sh.tftpl", {
        service_name = "dashboard-service"
        app_port     = var.app_port
        region_label = var.region_label
        aws_region   = data.aws_region.current.region
        waf_config   = var.waf_monitor_config
        environment  = var.app_environment
      }), "\r\n", "\n")) : null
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

  tags = { Name = "${var.name}-dashboard-app" }

  # Ensure outbound internet (NAT) exists before bootstrap runs.
  depends_on = [aws_route.private_internet]

  lifecycle {
    ignore_changes = [ami]
  }
}
