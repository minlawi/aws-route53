variable "name" {
  description = "Short prefix for the Web ACL, KMS alias, and CloudWatch Log Group (aws-waf-logs-<name>)."
  type        = string
}

variable "description" {
  description = "Description of the Regional AWS WAFv2 Web ACL."
  type        = string
  default     = "Regional AWS WAFv2 Web ACL protecting internal Application Load Balancer"
}

variable "associated_resource_arns" {
  description = "Map of static logical keys to Regional resource ARNs (e.g. ALB ARN) to associate with the Web ACL."
  type        = map(string)
  default     = {}
}

variable "count_mode_only" {
  description = "When true, run all rules in Count mode instead of Block so matches can be reviewed in logs first."
  type        = bool
  default     = false
}

variable "enable_rate_limit" {
  description = "Enable per-client-IP HTTP flood rate-based rule."
  type        = bool
  default     = true
}

variable "rate_limit" {
  description = "Maximum requests allowed per client IP within rate_limit_window_sec (minimum 10)."
  type        = number
  default     = 50

  validation {
    condition     = var.rate_limit >= 10
    error_message = "rate_limit must be at least 10 requests."
  }
}

variable "rate_limit_window_sec" {
  description = "Evaluation window in seconds for the rate-based rule (60, 120, 300, or 600)."
  type        = number
  default     = 60

  validation {
    condition     = contains([60, 120, 300, 600], var.rate_limit_window_sec)
    error_message = "rate_limit_window_sec must be one of 60, 120, 300, or 600."
  }
}

variable "rate_limit_response_code" {
  description = "HTTP status code returned when the rate-based rule blocks a request."
  type        = number
  default     = 429

  validation {
    condition     = var.rate_limit_response_code >= 200 && var.rate_limit_response_code <= 599
    error_message = "rate_limit_response_code must be a valid HTTP status code between 200 and 599."
  }
}

variable "rate_limit_exempt_uri_prefix" {
  description = "Lowercase URI path prefix exempted from RateLimitPerIP (e.g. /health for LB probes and live monitor API). Set to empty string to disable."
  type        = string
  default     = "/health"
}

variable "enable_common_rule_set" {
  description = "Enable AWSManagedRulesCommonRuleSet (700 WCUs)."
  type        = bool
  default     = true
}

variable "common_rule_set_count_overrides" {
  description = "List of rule names inside AWSManagedRulesCommonRuleSet to override to Count when count_mode_only is false."
  type        = list(string)
  default     = []
}

variable "enable_known_bad_inputs_rule_set" {
  description = "Enable AWSManagedRulesKnownBadInputsRuleSet (200 WCUs)."
  type        = bool
  default     = true
}

variable "enable_sqli_rule_set" {
  description = "Enable AWSManagedRulesSQLiRuleSet (200 WCUs)."
  type        = bool
  default     = true
}

variable "enable_logging" {
  description = "Enable AWS WAFv2 logging to a KMS-encrypted CloudWatch Log Group (aws-waf-logs-<name>)."
  type        = bool
  default     = true
}

variable "log_retention_days" {
  description = "CloudWatch Log Group retention in days."
  type        = number
  default     = 7
}

variable "kms_deletion_window_in_days" {
  description = "Waiting period in days before KMS key deletion on destroy (7-30)."
  type        = number
  default     = 7

  validation {
    condition     = var.kms_deletion_window_in_days >= 7 && var.kms_deletion_window_in_days <= 30
    error_message = "kms_deletion_window_in_days must be between 7 and 30."
  }
}

variable "redacted_headers" {
  description = "List of HTTP header names (lowercased) to redact from AWS WAF logs."
  type        = list(string)
  default     = ["authorization", "cookie"]
}

variable "tags" {
  description = "Additional tags applied to resources."
  type        = map(string)
  default     = {}
}
