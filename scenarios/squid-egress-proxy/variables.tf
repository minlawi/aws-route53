#------------------------------------------------------------------------------
# General
#------------------------------------------------------------------------------
variable "aws_region" {
  description = "AWS region to deploy into."
  type        = string
  default     = "ap-southeast-1"
}

variable "aws_profile" {
  description = "AWS CLI profile to use."
  type        = string
  default     = "default"
}

variable "project_name" {
  description = "Project name used as a prefix for resource names."
  type        = string
  default     = "demo"

  validation {
    condition     = can(regex("^[a-z0-9-]{1,12}$", var.project_name))
    error_message = "project_name must be 1-12 chars of lowercase letters, digits or hyphens (LB/TG names are limited to 32 chars)."
  }
}

variable "environment" {
  description = "Short scenario/environment suffix (e.g. sqd)."
  type        = string
  default     = "sqd"

  validation {
    condition     = can(regex("^[a-z0-9]{1,6}$", var.environment))
    error_message = "environment must be 1-6 lowercase alphanumeric chars."
  }
}

variable "tags" {
  description = "Additional tags applied to all resources."
  type        = map(string)
  default     = {}
}

#------------------------------------------------------------------------------
# Dashboard VPC
#------------------------------------------------------------------------------
variable "dashboard_vpc_cidr" {
  description = "CIDR block of the Dashboard VPC."
  type        = string
  default     = "10.10.0.0/16"

  validation {
    condition     = can(cidrhost(var.dashboard_vpc_cidr, 0))
    error_message = "dashboard_vpc_cidr must be a valid CIDR."
  }
}

variable "dashboard_public_subnet_cidrs" {
  description = "Public subnet CIDRs in the Dashboard VPC (NLB + NAT gateway)."
  type        = list(string)
  default     = ["10.10.1.0/24"]

  validation {
    condition     = length(var.dashboard_public_subnet_cidrs) >= 1
    error_message = "At least one public subnet is required."
  }
}

variable "dashboard_private_subnet_cidrs" {
  description = "Private subnet CIDRs in the Dashboard VPC (internal ALB, Squid NLB/EC2, app, TGW attachment)."
  type        = list(string)
  default     = ["10.10.11.0/24", "10.10.12.0/24"]

  validation {
    condition     = length(var.dashboard_private_subnet_cidrs) >= 2
    error_message = "An ALB needs at least two private subnets in different AZs."
  }
}

#------------------------------------------------------------------------------
# Counting VPC
#------------------------------------------------------------------------------
variable "counting_vpc_cidr" {
  description = "CIDR block of the Counting VPC."
  type        = string
  default     = "10.30.0.0/16"

  validation {
    condition     = can(cidrhost(var.counting_vpc_cidr, 0))
    error_message = "counting_vpc_cidr must be a valid CIDR."
  }
}

variable "counting_private_subnet_cidrs" {
  description = "Private subnet CIDRs in the Counting VPC (internal ALB, app, TGW attachment)."
  type        = list(string)
  default     = ["10.30.11.0/24", "10.30.12.0/24"]

  validation {
    condition     = length(var.counting_private_subnet_cidrs) >= 2
    error_message = "An ALB needs at least two private subnets in different AZs."
  }
}

#------------------------------------------------------------------------------
# Transit Gateway
#------------------------------------------------------------------------------
variable "tgw_amazon_side_asn" {
  description = "Private ASN for the Amazon side of the Transit Gateway."
  type        = number
  default     = 64512
}

#------------------------------------------------------------------------------
# Load Balancers
#------------------------------------------------------------------------------
variable "nlb_allowed_ingress_cidrs" {
  description = "CIDRs allowed to reach the public NLB on TCP/80."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "enable_deletion_protection" {
  description = "Enable deletion protection on load balancers."
  type        = bool
  default     = false
}

#------------------------------------------------------------------------------
# Compute / Applications
#------------------------------------------------------------------------------
variable "instance_type" {
  description = "EC2 instance type for the application and Squid servers."
  type        = string
  default     = "t3.micro"
}

variable "root_volume_size" {
  description = "Root EBS volume size (GiB)."
  type        = number
  default     = 10
}

variable "key_name" {
  description = "Optional EC2 key pair name. Leave null and use SSM Session Manager instead (recommended)."
  type        = string
  default     = null
}

variable "dashboard_app_port" {
  description = "Port the Dashboard app listens on."
  type        = number
  default     = 9002
}

variable "counting_app_port" {
  description = "Port the Counting app and internal ALB listen on."
  type        = number
  default     = 9001
}

variable "dashboard_app_download_url" {
  description = "Download URL (zip) of the dashboard-service binary."
  type        = string
  default     = "https://github.com/hashicorp/demo-consul-101/releases/download/v0.0.5/dashboard-service_linux_amd64.zip"
}

variable "counting_app_download_url" {
  description = "Download URL (zip) of the counting-service binary."
  type        = string
  default     = "https://github.com/hashicorp/demo-consul-101/releases/download/v0.0.5/counting-service_linux_amd64.zip"
}

#------------------------------------------------------------------------------
# Route 53 (Private Hosted Zone)
#------------------------------------------------------------------------------
variable "private_zone_name" {
  description = "Route 53 private hosted zone name."
  type        = string
  default     = "internal.example.com"
}

variable "counting_record_name" {
  description = "Record name (Alias A) pointing to the Counting internal ALB."
  type        = string
  default     = "counting"
}

variable "proxy_record_name" {
  description = "Record name (Alias A) pointing to the Squid Internal NLB."
  type        = string
  default     = "proxy"
}

#------------------------------------------------------------------------------
# Squid Egress Proxy
#------------------------------------------------------------------------------
variable "squid_proxy_port" {
  description = "TCP port Squid and the Internal NLB listen on."
  type        = number
  default     = 3128
}

variable "squid_allowed_domains" {
  description = "Approved destination domains allowed through the Squid egress proxy."
  type        = list(string)
  default     = ["github.com", ".githubusercontent.com"]
}

variable "squid_allowed_domain_regexes" {
  description = "Approved destination domain regex patterns allowed through Squid."
  type        = list(string)
  default     = ["^al2023-repos-.*\\.amazonaws\\.com$"]
}

variable "squid_allow_ssm_endpoints" {
  description = "Automatically allow regional AWS SSM endpoints (ssm, ssmmessages, ec2messages) in Squid."
  type        = bool
  default     = true
}

variable "squid_stats_port" {
  description = "TCP port for the read-only Squid access log stats endpoint polled by the Dashboard UI."
  type        = number
  default     = 3129
}

#------------------------------------------------------------------------------
# Live Monitor UI & AWS WAFv2 (Inbound Protection on Dashboard Internal ALB)
#------------------------------------------------------------------------------
variable "region_label" {
  description = "Friendly label shown on the built-in Dashboard UI."
  type        = string
  default     = "Singapore (WAF + Squid Egress Proxy - ap-southeast-1)"
}

variable "enable_waf" {
  description = "Attach a Regional AWS WAFv2 Web ACL to the Internal Dashboard ALB."
  type        = bool
  default     = true
}

variable "enable_live_monitor" {
  description = "Display both the Live 4-Rule WAF Monitor and Live Squid Egress Monitor on the Dashboard UI."
  type        = bool
  default     = true
}

variable "waf_count_mode_only" {
  description = "When true, run all WAF rules in Count mode instead of Block."
  type        = bool
  default     = false
}

variable "waf_rate_limit" {
  description = "Max requests allowed per client IP within waf_rate_limit_window_sec (minimum 10)."
  type        = number
  default     = 50
}

variable "waf_rate_limit_window_sec" {
  description = "Evaluation window in seconds for the rate-based rule (60, 120, 300, or 600)."
  type        = number
  default     = 60
}

variable "waf_rate_limit_response_code" {
  description = "HTTP status code returned when RateLimitPerIP blocks a client IP."
  type        = number
  default     = 429
}

variable "waf_rate_limit_exempt_uri_prefix" {
  description = "Lowercase URI prefix exempted from RateLimitPerIP so LB health probes and live monitors stay online."
  type        = string
  default     = "/health"
}

variable "waf_enable_logging" {
  description = "Enable WAF logging to a KMS-encrypted CloudWatch Log Group (aws-waf-logs-<name>)."
  type        = bool
  default     = true
}

variable "waf_log_retention_days" {
  description = "CloudWatch Log Group retention in days for WAF logs."
  type        = number
  default     = 7
}

variable "waf_redacted_headers" {
  description = "HTTP headers redacted before AWS WAF writes logs."
  type        = list(string)
  default     = ["authorization", "cookie"]
}
