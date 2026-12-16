variable "name" {
  description = "Short resource name prefix (keep short so ELB/TG names stay <= 32 chars)."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block of the Dashboard VPC."
  type        = string
  default     = "10.10.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid CIDR."
  }
}

variable "public_subnet_cidrs" {
  description = "Public subnet CIDRs in the Dashboard VPC (NLB + NAT gateway). The NAT gateway is placed in the first one."
  type        = list(string)
  default     = ["10.10.1.0/24"]

  validation {
    condition     = length(var.public_subnet_cidrs) >= 1
    error_message = "At least one public subnet is required."
  }
}

variable "private_subnet_cidrs" {
  description = "Private subnet CIDRs in the Dashboard VPC (internal ALB and app instance)."
  type        = list(string)
  default     = ["10.10.11.0/24", "10.10.12.0/24"]

  validation {
    condition     = length(var.private_subnet_cidrs) >= 2
    error_message = "An ALB needs at least two private subnets in different AZs."
  }
}

variable "nlb_allowed_ingress_cidrs" {
  description = "CIDRs allowed to reach the public NLB on TCP/80."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "upstream_cidrs" {
  description = "Upstream VPC CIDRs the Dashboard App SG may reach on upstream_port (empty when no upstream)."
  type        = list(string)
  default     = []
}

variable "upstream_port" {
  description = "Port of the upstream service (e.g. Counting ALB)."
  type        = number
  default     = 9001
}

variable "app_port" {
  description = "Port the Dashboard app listens on."
  type        = number
  default     = 9002
}

variable "app_download_url" {
  description = "Download URL (zip) of the dashboard-service binary."
  type        = string
  default     = "https://github.com/hashicorp/demo-consul-101/releases/download/v0.0.5/dashboard-service_linux_amd64.zip"
}

variable "app_environment" {
  description = "Environment variables injected into the systemd unit."
  type        = map(string)
  default     = {}
}

variable "instance_type" {
  description = "EC2 instance type for the Dashboard server."
  type        = string
  default     = "t3.micro"
}

variable "root_volume_size" {
  description = "Root EBS volume size (GiB)."
  type        = number
  default     = 10
}

variable "iam_instance_profile_name" {
  description = "IAM instance profile name attached to the EC2 instance (SSM Session Manager)."
  type        = string
}

variable "key_name" {
  description = "Optional EC2 key pair name. Leave null to use SSM Session Manager only."
  type        = string
  default     = null
}

variable "enable_deletion_protection" {
  description = "Enable deletion protection on NLB and ALB."
  type        = bool
  default     = false
}

variable "strict_sg_references" {
  description = "When true, use strict SG-to-SG references instead of VPC CIDR for NLB -> ALB and ALB <-> App rules."
  type        = bool
  default     = false
}

variable "use_region_info_page" {
  description = "When true, serve a lightweight built-in Python Region Info page (showing Region/AZ/Instance ID) instead of downloading the Consul demo dashboard binary."
  type        = bool
  default     = false
}

variable "region_label" {
  description = "Friendly label shown on the built-in Region Info page (e.g. Singapore Primary)."
  type        = string
  default     = ""
}

variable "enable_waf_monitor" {
  description = "When true, render templates/waf-monitor-userdata.sh.tftpl with a live AWS WAFv2 rule monitor UI."
  type        = bool
  default     = false
}

variable "waf_monitor_config" {
  description = "AWS WAFv2 metadata passed to the live monitor Dashboard UI when enable_waf_monitor is true."
  type = object({
    web_acl_name      = string
    web_acl_arn       = string
    log_group_name    = string
    rate_limit_metric = string
    common_metric     = string
    known_bad_metric  = string
    sqli_metric       = string
  })
  default = null
}

variable "squid_stats_url" {
  description = "Optional Squid stats endpoint URL (e.g. http://10.10.11.x:3129/stats) to display a live Squid egress monitor alongside the WAF monitor."
  type        = string
  default     = null
}

variable "squid_proxy_url" {
  description = "Optional Squid forward proxy URL (e.g. http://proxy.internal.example.com:3128) used by Dashboard EC2 outbound traffic and 1-click Squid tester."
  type        = string
  default     = null
}

variable "squid_no_proxy" {
  description = "Comma-separated hosts/domains bypassed by squid_proxy_url."
  type        = string
  default     = "169.254.169.254,localhost,127.0.0.1"
}

variable "allow_direct_https_egress" {
  description = "Allow direct TCP/443 -> 0.0.0.0/0 egress from Dashboard App SG. Set false when routing all outbound traffic through Squid."
  type        = bool
  default     = true
}

variable "enable_nat_gateway" {
  description = "Create a NAT Gateway in the first public subnet and a 0.0.0.0/0 -> NAT route on the private route table."
  type        = bool
  default     = true
}

variable "enable_public_route_table_associations" {
  description = "Associate Dashboard public subnets with the default public route table (set false when wiring per-AZ Ingress GWLBE route tables)."
  type        = bool
  default     = true
}

variable "suricata_monitor_config" {
  description = "Optional Suricata CloudWatch Logs and authenticated test token config for the 3-in-1 Dashboard UI."
  type = object({
    log_group_name = string
    test_token     = string
  })
  default = null
}

variable "health_check_interval" {
  description = "ALB/NLB target group health check interval in seconds (5-300). Lower values speed up failover detection."
  type        = number
  default     = 5

  validation {
    condition     = var.health_check_interval >= 5 && var.health_check_interval <= 300
    error_message = "health_check_interval must be between 5 and 300 seconds."
  }
}

variable "health_check_timeout" {
  description = "ALB/NLB target group health check timeout in seconds (2-120, must be < health_check_interval)."
  type        = number
  default     = 2

  validation {
    condition     = var.health_check_timeout >= 2 && var.health_check_timeout <= 120 && var.health_check_timeout < var.health_check_interval
    error_message = "health_check_timeout must be between 2 and 120 seconds and less than health_check_interval."
  }
}

variable "health_check_healthy_threshold" {
  description = "Consecutive health check successes required before considering an unhealthy target healthy (2-10)."
  type        = number
  default     = 2

  validation {
    condition     = var.health_check_healthy_threshold >= 2 && var.health_check_healthy_threshold <= 10
    error_message = "health_check_healthy_threshold must be between 2 and 10."
  }
}

variable "health_check_unhealthy_threshold" {
  description = "Consecutive health check failures required before considering a target unhealthy (2-10)."
  type        = number
  default     = 2

  validation {
    condition     = var.health_check_unhealthy_threshold >= 2 && var.health_check_unhealthy_threshold <= 10
    error_message = "health_check_unhealthy_threshold must be between 2 and 10."
  }
}
