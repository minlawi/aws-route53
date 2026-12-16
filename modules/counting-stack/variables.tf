variable "name" {
  description = "Short resource name prefix (keep short so ELB/TG names stay <= 32 chars)."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block of the Counting VPC."
  type        = string
  default     = "10.30.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid CIDR."
  }
}

variable "private_subnet_cidrs" {
  description = "Private subnet CIDRs in the Counting VPC (internal ALB and app instance)."
  type        = list(string)
  default     = ["10.30.11.0/24", "10.30.12.0/24"]

  validation {
    condition     = length(var.private_subnet_cidrs) >= 2
    error_message = "An ALB needs at least two private subnets in different AZs."
  }
}

variable "allowed_ingress_cidrs" {
  description = "CIDRs allowed to reach the Counting internal ALB on app_port."
  type        = list(string)
  default     = ["10.10.0.0/16"]
}

variable "app_port" {
  description = "Port the Counting app and internal ALB listen on."
  type        = number
  default     = 9001
}

variable "app_download_url" {
  description = "Download URL (zip) of the counting-service binary."
  type        = string
  default     = "https://github.com/hashicorp/demo-consul-101/releases/download/v0.0.5/counting-service_linux_amd64.zip"
}

variable "app_environment" {
  description = "Environment variables injected into the systemd unit (e.g. HTTP_PROXY/HTTPS_PROXY)."
  type        = map(string)
  default     = {}
}

variable "egress_proxy_url" {
  description = "Optional outbound HTTP/HTTPS forward proxy URL (e.g. http://proxy.internal.example.com:3128). Leave null for direct NAT egress."
  type        = string
  default     = null
}

variable "egress_no_proxy" {
  description = "Comma-separated hosts/domains bypassed by egress_proxy_url."
  type        = string
  default     = "169.254.169.254,localhost,127.0.0.1"
}

variable "allow_all_egress" {
  description = "Allow all outbound traffic from the Counting app instance. Set false to lock down egress via custom_egress_rules."
  type        = bool
  default     = true
}

variable "custom_egress_rules" {
  description = "Optional custom egress rules for the Counting app SG (e.g. TCP/3128 to Squid proxy)."
  type = map(object({
    description = string
    ip_protocol = string
    from_port   = optional(number)
    to_port     = optional(number)
    cidr_ipv4   = string
  }))
  default = {}
}

variable "instance_type" {
  description = "EC2 instance type for the Counting server."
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
  description = "Enable deletion protection on the internal ALB."
  type        = bool
  default     = false
}

variable "strict_sg_references" {
  description = "When true, use strict SG-to-SG references instead of VPC CIDR for ALB <-> App rules."
  type        = bool
  default     = false
}

variable "dynamodb_table_name" {
  description = "Optional DynamoDB Global Table name for cross-region synced counting. Leave null to use the standalone in-memory counting-service binary."
  type        = string
  default     = null
}

variable "enable_dynamodb_vpc_endpoint" {
  description = "Create a free DynamoDB Gateway VPC Endpoint attached to the Counting private route table so DynamoDB traffic stays off the NAT Gateway."
  type        = bool
  default     = false
}

variable "health_check_interval" {
  description = "ALB target group health check interval in seconds (5-300). Lower values speed up failover detection."
  type        = number
  default     = 5

  validation {
    condition     = var.health_check_interval >= 5 && var.health_check_interval <= 300
    error_message = "health_check_interval must be between 5 and 300 seconds."
  }
}

variable "health_check_timeout" {
  description = "ALB target group health check timeout in seconds (2-120, must be < health_check_interval)."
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
