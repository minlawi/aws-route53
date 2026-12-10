#------------------------------------------------------------------------------
# General
#------------------------------------------------------------------------------
variable "aws_region" {
  description = "Primary AWS region (Dashboard + Counting v1)."
  type        = string
  default     = "ap-southeast-1"
}

variable "secondary_aws_region" {
  description = "Secondary AWS region (Counting v2 + peered TGW)."
  type        = string
  default     = "ap-northeast-1"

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
  description = "Short scenario/environment suffix (e.g. wgt)."
  type        = string
  default     = "wgt"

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
# Dashboard VPC (Primary Region)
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
  description = "Private subnet CIDRs in the Dashboard VPC (internal ALB, app, TGW attachment)."
  type        = list(string)
  default     = ["10.10.11.0/24", "10.10.12.0/24"]

  validation {
    condition     = length(var.dashboard_private_subnet_cidrs) >= 2
    error_message = "An ALB needs at least two private subnets in different AZs."
  }
}

#------------------------------------------------------------------------------
# Counting v1 VPC (Primary Region)
#------------------------------------------------------------------------------
variable "counting_vpc_cidr" {
  description = "CIDR block of the Counting v1 VPC."
  type        = string
  default     = "10.30.0.0/16"

  validation {
    condition     = can(cidrhost(var.counting_vpc_cidr, 0))
    error_message = "counting_vpc_cidr must be a valid CIDR."
  }
}

variable "counting_private_subnet_cidrs" {
  description = "Private subnet CIDRs in the Counting v1 VPC (internal ALB, app, TGW attachment)."
  type        = list(string)
  default     = ["10.30.11.0/24", "10.30.12.0/24"]

  validation {
    condition     = length(var.counting_private_subnet_cidrs) >= 2
    error_message = "An ALB needs at least two private subnets in different AZs."
  }
}

#------------------------------------------------------------------------------
# Counting v2 VPC (Secondary Region)
#------------------------------------------------------------------------------
variable "counting_v2_vpc_cidr" {
  description = "CIDR block of the Counting v2 VPC in secondary_aws_region (must not overlap Dashboard or Counting v1)."
  type        = string
  default     = "10.40.0.0/16"

  validation {
    condition     = can(cidrhost(var.counting_v2_vpc_cidr, 0))
    error_message = "counting_v2_vpc_cidr must be a valid CIDR."
  }
}

variable "counting_v2_private_subnet_cidrs" {
  description = "Private subnet CIDRs in the Counting v2 VPC (internal ALB, app, TGW attachment)."
  type        = list(string)
  default     = ["10.40.11.0/24", "10.40.12.0/24"]

  validation {
    condition     = length(var.counting_v2_private_subnet_cidrs) >= 2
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
# Route 53 Weighted Routing
#------------------------------------------------------------------------------
variable "counting_v1_weight" {
  description = "Relative Route 53 weight (0-255) for Counting v1 in the primary region."
  type        = number
  default     = 80

  validation {
    condition     = var.counting_v1_weight >= 0 && var.counting_v1_weight <= 255 && floor(var.counting_v1_weight) == var.counting_v1_weight
    error_message = "counting_v1_weight must be an integer between 0 and 255."
  }
}

variable "counting_v2_weight" {
  description = "Relative Route 53 weight (0-255) for Counting v2 in the secondary region."
  type        = number
  default     = 20

  validation {
    condition     = var.counting_v2_weight >= 0 && var.counting_v2_weight <= 255 && floor(var.counting_v2_weight) == var.counting_v2_weight
    error_message = "counting_v2_weight must be an integer between 0 and 255."
  }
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
  description = "EC2 instance type for the application servers."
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
  description = "Port the Counting app and internal ALBs listen on."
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
  default     = "internal.helloklaus.xyz"
}

variable "counting_record_name" {
  description = "Record name (Weighted Alias A) pointing to the Counting internal ALBs."
  type        = string
  default     = "counting"
}

#------------------------------------------------------------------------------
# Cross-Region Synced Counter (DynamoDB Global Table)
#------------------------------------------------------------------------------
variable "enable_synced_counter" {
  description = "Sync the counting value across primary and secondary Regions using a PAY_PER_REQUEST DynamoDB Global Table (~$0 lab cost)."
  type        = bool
  default     = true
}
