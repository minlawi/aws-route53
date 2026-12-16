variable "name" {
  description = "Short resource name prefix (keep short so LB/TG names stay <= 32 chars)."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block of the Inspection VPC."
  type        = string
  default     = "10.30.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid CIDR."
  }
}

variable "az_count" {
  description = "Number of Availability Zones to deploy Inspection subnets and GWLBEs across (easily expandable)."
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 1 && var.az_count <= 3
    error_message = "az_count must be between 1 and 3."
  }
}

variable "gwlbe_central_subnet_cidrs" {
  description = "Per-AZ /28 subnet CIDRs for Central GWLB Endpoints in the Inspection VPC."
  type        = list(string)
  default     = ["10.30.10.0/28", "10.30.10.16/28"]

  validation {
    condition     = alltrue([for c in var.gwlbe_central_subnet_cidrs : endswith(c, "/28")])
    error_message = "All GWLBE subnets must use a /28 CIDR block."
  }
}

variable "tgw_attach_subnet_cidrs" {
  description = "Per-AZ /28 subnet CIDRs for Transit Gateway attachments in the Inspection VPC."
  type        = list(string)
  default     = ["10.30.20.0/28", "10.30.20.16/28"]
}

variable "appliance_subnet_cidrs" {
  description = "Per-AZ /26 subnet CIDRs for GWLB and Suricata EC2 instances."
  type        = list(string)
  default     = ["10.30.30.0/26", "10.30.30.64/26"]
}

variable "zonal_nat_public_subnet_cidrs" {
  description = "Per-AZ /28 public subnet CIDRs used only when nat_gateway_mode is set to zonal."
  type        = list(string)
  default     = ["10.30.1.0/28", "10.30.1.16/28"]
}

variable "nat_gateway_mode" {
  description = "NAT Gateway mode in Inspection VPC: regional (1 Regional NAT GW) or zonal (1 Zonal NAT GW per AZ)."
  type        = string
  default     = "regional"

  validation {
    condition     = contains(["regional", "zonal"], var.nat_gateway_mode)
    error_message = "nat_gateway_mode must be 'regional' or 'zonal'."
  }
}

variable "suricata_az_count" {
  description = "Number of AZs in which to launch a Suricata EC2 appliance (1 for lab, or az_count for multi-AZ HA)."
  type        = number
  default     = 1

  validation {
    condition     = var.suricata_az_count >= 1
    error_message = "suricata_az_count must be at least 1."
  }
}

variable "spoke_vpc_cidrs" {
  description = "List of spoke VPC CIDRs (e.g. Dashboard and Counting VPCs) routed through Inspection GWLBEs."
  type        = list(string)
}

variable "instance_type" {
  description = "EC2 instance type for Suricata appliance (t3.small recommended for inline NFQUEUE + CloudWatch Agent)."
  type        = string
  default     = "t3.small"
}

variable "root_volume_size" {
  description = "Root EBS volume size (GiB) for Suricata EC2."
  type        = number
  default     = 16
}

variable "iam_instance_profile_name" {
  description = "IAM instance profile name for Suricata EC2 (SSM + scoped CloudWatch Logs write)."
  type        = string
}

variable "key_name" {
  description = "Optional EC2 key pair name (leave null for SSM only)."
  type        = string
  default     = null
}

variable "log_retention_days" {
  description = "CloudWatch Log Group retention in days for Suricata eve.json logs."
  type        = number
  default     = 7
}

variable "enable_deletion_protection" {
  description = "Enable deletion protection on the Gateway Load Balancer."
  type        = bool
  default     = false
}
