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
    error_message = "project_name must be 1-12 chars of lowercase letters, digits or hyphens."
  }
}

variable "environment" {
  description = "Short scenario suffix (e.g. ids)."
  type        = string
  default     = "ids"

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
# Dashboard VPC (10.10.0.0/16)
#------------------------------------------------------------------------------
variable "dashboard_vpc_cidr" {
  description = "CIDR block of the Dashboard VPC."
  type        = string
  default     = "10.10.0.0/16"
}

variable "dashboard_public_subnet_cidrs" {
  description = "Per-AZ public subnet CIDRs in Dashboard VPC (Public NLB)."
  type        = list(string)
  default     = ["10.10.1.0/26", "10.10.1.64/26"]
}

variable "dashboard_private_subnet_cidrs" {
  description = "Per-AZ private subnet CIDRs in Dashboard VPC (Internal ALB, Dashboard EC2, Squid, TGW)."
  type        = list(string)
  default     = ["10.10.11.0/25", "10.10.12.0/25"]
}

variable "dashboard_gwlbe_ingress_subnet_cidrs" {
  description = "Per-AZ /28 subnet CIDRs for Ingress GWLB Endpoints in Dashboard VPC."
  type        = list(string)
  default     = ["10.10.20.0/28", "10.10.20.16/28"]

  validation {
    condition     = alltrue([for c in var.dashboard_gwlbe_ingress_subnet_cidrs : endswith(c, "/28")])
    error_message = "All Ingress GWLBE subnets must use a /28 CIDR block."
  }
}

#------------------------------------------------------------------------------
# Counting VPC (10.20.0.0/16)
#------------------------------------------------------------------------------
variable "counting_vpc_cidr" {
  description = "CIDR block of the Counting VPC."
  type        = string
  default     = "10.20.0.0/16"
}

variable "counting_private_subnet_cidrs" {
  description = "Per-AZ private subnet CIDRs in Counting VPC."
  type        = list(string)
  default     = ["10.20.11.0/25", "10.20.12.0/25"]
}

#------------------------------------------------------------------------------
# Inspection VPC (10.30.0.0/16)
#------------------------------------------------------------------------------
variable "inspection_vpc_cidr" {
  description = "CIDR block of the Inspection VPC."
  type        = string
  default     = "10.30.0.0/16"
}

variable "inspection_az_count" {
  description = "Number of Availability Zones for Inspection VPC GWLBEs and TGW attachments."
  type        = number
  default     = 2
}

variable "inspection_gwlbe_central_subnet_cidrs" {
  description = "Per-AZ /28 subnet CIDRs for Central GWLBEs in Inspection VPC."
  type        = list(string)
  default     = ["10.30.10.0/28", "10.30.10.16/28"]
}

variable "inspection_tgw_attach_subnet_cidrs" {
  description = "Per-AZ /28 subnet CIDRs for TGW attachments in Inspection VPC."
  type        = list(string)
  default     = ["10.30.20.0/28", "10.30.20.16/28"]
}

variable "inspection_appliance_subnet_cidrs" {
  description = "Per-AZ /26 subnet CIDRs for GWLB and Suricata EC2 in Inspection VPC."
  type        = list(string)
  default     = ["10.30.30.0/26", "10.30.30.64/26"]
}

variable "nat_gateway_mode" {
  description = "Inspection VPC NAT Gateway mode: regional (1 Regional NAT GW) or zonal (1 Zonal NAT GW per AZ)."
  type        = string
  default     = "regional"
}

variable "suricata_az_count" {
  description = "Number of AZs running Suricata EC2 appliances (1 for lab, or 2 for multi-AZ HA)."
  type        = number
  default     = 1
}

#------------------------------------------------------------------------------
# Transit Gateway, Load Balancers, WAF, Squid, DNS
#------------------------------------------------------------------------------
variable "tgw_amazon_side_asn" {
  description = "Private ASN for the Transit Gateway."
  type        = number
  default     = 64512
}

variable "nlb_allowed_ingress_cidrs" {
  description = "CIDRs allowed to reach the Public NLB on TCP/80."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "enable_deletion_protection" {
  description = "Enable deletion protection on load balancers."
  type        = bool
  default     = false
}

variable "dashboard_app_port" {
  description = "Port the Dashboard app listens on."
  type        = number
  default     = 9002
}

variable "counting_app_port" {
  description = "Port the Counting app listens on."
  type        = number
  default     = 9001
}

variable "counting_app_download_url" {
  description = "Download URL for the counting-service binary."
  type        = string
  default     = "https://github.com/hashicorp/demo-consul-101/releases/download/v0.0.5/counting-service_linux_amd64.zip"
}

variable "region_label" {
  description = "Friendly label shown in the Dashboard UI."
  type        = string
  default     = "Singapore (GWLB + Suricata + WAF + Squid)"
}

variable "instance_type" {
  description = "EC2 instance type for Dashboard, Counting, and Squid."
  type        = string
  default     = "t3.micro"
}

variable "suricata_instance_type" {
  description = "EC2 instance type for Suricata inspection appliance."
  type        = string
  default     = "t3.small"
}

variable "root_volume_size" {
  description = "Root EBS volume size (GiB) for app and proxy instances."
  type        = number
  default     = 10
}

variable "key_name" {
  description = "Optional EC2 key pair name (leave null for SSM Session Manager only)."
  type        = string
  default     = null
}

variable "waf_rate_limit_requests" {
  description = "Max requests per 60s from a single client IP before WAF returns HTTP 429."
  type        = number
  default     = 100
}

variable "waf_log_retention_days" {
  description = "CloudWatch Log Group retention in days for WAF and Suricata logs."
  type        = number
  default     = 7
}

variable "squid_proxy_port" {
  description = "TCP port for Squid Internal NLB."
  type        = number
  default     = 3128
}

variable "squid_stats_port" {
  description = "TCP port for Squid live stats and rules API."
  type        = number
  default     = 3129
}

variable "squid_allowed_domains" {
  description = "Additional outbound domains allowed through Squid."
  type        = list(string)
  default     = ["github.com", ".githubusercontent.com"]
}

variable "squid_allowed_domain_regexes" {
  description = "Regexes allowed through Squid (e.g. AL2023 package repos)."
  type        = list(string)
  default     = ["^al2023-repos-.*\\.amazonaws\\.com$"]
}

variable "private_zone_name" {
  description = "Route 53 Private Hosted Zone domain."
  type        = string
  default     = "internal.example.com"
}

variable "counting_record_name" {
  description = "DNS record name for Counting Internal ALB."
  type        = string
  default     = "counting"
}

variable "proxy_record_name" {
  description = "DNS record name for Squid Internal NLB."
  type        = string
  default     = "proxy"
}
