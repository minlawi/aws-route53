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
