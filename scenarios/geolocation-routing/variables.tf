#------------------------------------------------------------------------------
# General
#------------------------------------------------------------------------------
variable "aws_region" {
  description = "Primary AWS region."
  type        = string
  default     = "ap-southeast-1"
}

variable "secondary_aws_region" {
  description = "Secondary AWS region (must be different from aws_region)."
  type        = string
  default     = "us-east-1"

  validation {
    condition     = var.secondary_aws_region != var.aws_region
    error_message = "secondary_aws_region must be different from aws_region."
  }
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
  description = "Short scenario/environment suffix (e.g. geo)."
  type        = string
  default     = "geo"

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

variable "primary_region_label" {
  description = "Friendly label shown on the primary region web page."
  type        = string
  default     = "Singapore (SG - ap-southeast-1)"
}

variable "secondary_region_label" {
  description = "Friendly label shown on the secondary region web page."
  type        = string
  default     = "United States (US - us-east-1)"
}

#------------------------------------------------------------------------------
# Primary Region VPC
#------------------------------------------------------------------------------
variable "primary_vpc_cidr" {
  description = "CIDR block of the primary region Dashboard VPC."
  type        = string
  default     = "10.10.0.0/16"

  validation {
    condition     = can(cidrhost(var.primary_vpc_cidr, 0))
    error_message = "primary_vpc_cidr must be a valid CIDR."
  }
}

variable "primary_public_subnet_cidrs" {
  description = "Public subnet CIDRs in the primary region VPC (NLB + NAT gateway)."
  type        = list(string)
  default     = ["10.10.1.0/24"]

  validation {
    condition     = length(var.primary_public_subnet_cidrs) >= 1
    error_message = "At least one public subnet is required."
  }
}

variable "primary_private_subnet_cidrs" {
  description = "Private subnet CIDRs in the primary region VPC (internal ALB + EC2)."
  type        = list(string)
  default     = ["10.10.11.0/24", "10.10.12.0/24"]

  validation {
    condition     = length(var.primary_private_subnet_cidrs) >= 2
    error_message = "An ALB needs at least two private subnets in different AZs."
  }
}

#------------------------------------------------------------------------------
# Secondary Region VPC
#------------------------------------------------------------------------------
variable "secondary_vpc_cidr" {
  description = "CIDR block of the secondary region Dashboard VPC."
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrhost(var.secondary_vpc_cidr, 0))
    error_message = "secondary_vpc_cidr must be a valid CIDR."
  }
}

variable "secondary_public_subnet_cidrs" {
  description = "Public subnet CIDRs in the secondary region VPC (NLB + NAT gateway)."
  type        = list(string)
  default     = ["10.20.1.0/24"]

  validation {
    condition     = length(var.secondary_public_subnet_cidrs) >= 1
    error_message = "At least one public subnet is required."
  }
}

variable "secondary_private_subnet_cidrs" {
  description = "Private subnet CIDRs in the secondary region VPC (internal ALB + EC2)."
  type        = list(string)
  default     = ["10.20.11.0/24", "10.20.12.0/24"]

  validation {
    condition     = length(var.secondary_private_subnet_cidrs) >= 2
    error_message = "An ALB needs at least two private subnets in different AZs."
  }
}

#------------------------------------------------------------------------------
# Shared Counting VPC (Primary Region)
#------------------------------------------------------------------------------
variable "counting_vpc_cidr" {
  description = "CIDR block of the shared Counting VPC in aws_region."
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
# Transit Gateways
#------------------------------------------------------------------------------
variable "tgw_amazon_side_asn" {
  description = "Private ASN for the primary region Transit Gateway."
  type        = number
  default     = 64512
}

variable "secondary_tgw_amazon_side_asn" {
  description = "Private ASN for the secondary region Transit Gateway (distinct from tgw_amazon_side_asn)."
  type        = number
  default     = 64513
}

#------------------------------------------------------------------------------
# Route 53 Geolocation Policy
#------------------------------------------------------------------------------
variable "primary_geo_country" {
  description = "ISO 3166-1 alpha-2 country code routed to the primary region Public NLB (e.g. SG)."
  type        = string
  default     = "SG"

  validation {
    condition     = can(regex("^[A-Z]{2}$", var.primary_geo_country))
    error_message = "primary_geo_country must be a 2-letter uppercase ISO country code (for example SG)."
  }
}

variable "secondary_geo_country" {
  description = "ISO 3166-1 alpha-2 country code routed to the secondary region Public NLB (e.g. US)."
  type        = string
  default     = "US"

  validation {
    condition     = can(regex("^[A-Z]{2}$", var.secondary_geo_country)) && var.secondary_geo_country != var.primary_geo_country
    error_message = "secondary_geo_country must be a 2-letter uppercase ISO country code different from primary_geo_country."
  }
}

variable "default_geo_target" {
  description = "Which region serves the mandatory Route 53 Geolocation '*' Default record (primary or secondary)."
  type        = string
  default     = "secondary"

  validation {
    condition     = contains(["primary", "secondary"], var.default_geo_target)
    error_message = "default_geo_target must be either \"primary\" or \"secondary\"."
  }
}

#------------------------------------------------------------------------------
# Public DNS & Cloudflare Delegation
#------------------------------------------------------------------------------
variable "parent_domain" {
  description = "Parent domain hosted in Cloudflare (e.g. example.com)."
  type        = string
  default     = "example.com"
}

variable "public_subdomain" {
  description = "Subdomain delegated from Cloudflare to Route 53 (e.g. geo -> geo.example.com)."
  type        = string
  default     = "geo"
}

variable "record_name" {
  description = "Record name inside the delegated Route 53 public zone (e.g. dashboard -> dashboard.geo.example.com)."
  type        = string
  default     = "dashboard"
}

variable "enable_cloudflare_delegation" {
  description = "When true, automatically create 4 NS records in Cloudflare delegating public_subdomain to Route 53."
  type        = bool
  default     = true
}

variable "cloudflare_zone_id" {
  description = "Cloudflare Zone ID for parent_domain (required when enable_cloudflare_delegation = true)."
  type        = string
  default     = null
}

variable "ns_ttl" {
  description = "TTL in seconds for Cloudflare NS delegation records."
  type        = number
  default     = 300
}

#------------------------------------------------------------------------------
# Load Balancers
#------------------------------------------------------------------------------
variable "nlb_allowed_ingress_cidrs" {
  description = "CIDRs allowed to reach the public NLBs on TCP/80 (use [\"0.0.0.0/0\"] for global geolocation/dnschecker tests or your /32 IP)."
  type        = list(string)
  default     = ["0.0.0.0/0"]

  validation {
    condition     = length(var.nlb_allowed_ingress_cidrs) >= 1 && alltrue([for c in var.nlb_allowed_ingress_cidrs : can(cidrhost(c, 0))])
    error_message = "nlb_allowed_ingress_cidrs must contain at least one valid IPv4 CIDR block."
  }
}

variable "enable_deletion_protection" {
  description = "Enable deletion protection on load balancers."
  type        = bool
  default     = false
}

#------------------------------------------------------------------------------
# Compute
#------------------------------------------------------------------------------
variable "instance_type" {
  description = "EC2 instance type for the regional web servers."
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
  description = "Port the regional Dashboard app listens on."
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

variable "use_region_info_page" {
  description = "When true, serve the built-in Dashboard UI showing Region, live Counter, Browser RTT (ms), and Backend TGW RTT (ms)."
  type        = bool
  default     = true
}

#------------------------------------------------------------------------------
# Private DNS (Internal Counting Service)
#------------------------------------------------------------------------------
variable "private_zone_name" {
  description = "Route 53 private hosted zone name for the shared Counting backend."
  type        = string
  default     = "internal.example.com"
}

variable "counting_record_name" {
  description = "Record name (Alias A) pointing to the Counting internal ALB."
  type        = string
  default     = "counting"
}
