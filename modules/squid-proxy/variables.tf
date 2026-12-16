variable "name" {
  description = "Short resource name prefix (keep short so ELB/TG names stay <= 32 chars)."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID where the Squid proxy EC2 and Internal NLB are deployed."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnet IDs for the Internal NLB and Squid EC2 instance."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 1
    error_message = "At least one private subnet ID is required."
  }
}

variable "allowed_client_cidrs" {
  description = "Client CIDRs allowed to send proxy traffic to the Squid Internal NLB (e.g. Counting private subnets)."
  type        = list(string)

  validation {
    condition     = length(var.allowed_client_cidrs) >= 1
    error_message = "At least one allowed client CIDR is required."
  }
}

variable "proxy_port" {
  description = "TCP port Squid and the Internal NLB listen on."
  type        = number
  default     = 3128
}

variable "allowed_domains" {
  description = "Approved destination domains for Squid dstdomain ACL."
  type        = list(string)
  default     = ["github.com", ".githubusercontent.com"]
}

variable "allowed_domain_regexes" {
  description = "Approved destination domain regex patterns for Squid dstdom_regex ACL."
  type        = list(string)
  default     = ["^al2023-repos-.*\\.amazonaws\\.com$"]
}

variable "allow_ssm_endpoints" {
  description = "Automatically allow regional AWS SSM endpoints (ssm, ssmmessages, ec2messages) in Squid."
  type        = bool
  default     = true
}

variable "instance_type" {
  description = "EC2 instance type for the Squid proxy server."
  type        = string
  default     = "t3.micro"
}

variable "root_volume_size" {
  description = "Root EBS volume size (GiB)."
  type        = number
  default     = 10
}

variable "iam_instance_profile_name" {
  description = "IAM instance profile name attached to the Squid EC2 instance (SSM Session Manager)."
  type        = string
}

variable "key_name" {
  description = "Optional EC2 key pair name. Leave null to use SSM Session Manager only."
  type        = string
  default     = null
}

variable "enable_deletion_protection" {
  description = "Enable deletion protection on the Internal NLB."
  type        = bool
  default     = false
}

variable "enable_stats_api" {
  description = "When true, run a lightweight read-only HTTP stats helper on stats_port reading /var/log/squid/access.log."
  type        = bool
  default     = false
}

variable "stats_port" {
  description = "TCP port for the read-only Squid stats helper when enable_stats_api is true."
  type        = number
  default     = 3129
}
