output "web_acl_arn" {
  description = "ARN of the Regional AWS WAFv2 Web ACL."
  value       = aws_wafv2_web_acl.this.arn
}

output "web_acl_id" {
  description = "ID of the Regional AWS WAFv2 Web ACL."
  value       = aws_wafv2_web_acl.this.id
}

output "web_acl_name" {
  description = "Name of the Regional AWS WAFv2 Web ACL."
  value       = aws_wafv2_web_acl.this.name
}

output "web_acl_capacity" {
  description = "Web ACL capacity units (WCUs) currently used."
  value       = aws_wafv2_web_acl.this.capacity
}

output "log_group_name" {
  description = "CloudWatch Log Group name for WAF logs (null when logging is disabled)."
  value       = var.enable_logging ? aws_cloudwatch_log_group.waf[0].name : null
}

output "log_group_arn" {
  description = "CloudWatch Log Group ARN for WAF logs (null when logging is disabled)."
  value       = var.enable_logging ? aws_cloudwatch_log_group.waf[0].arn : null
}

output "kms_key_arn" {
  description = "KMS key ARN encrypting WAF logs (null when logging is disabled)."
  value       = var.enable_logging ? aws_kms_key.waf_logs[0].arn : null
}

output "rule_metric_names" {
  description = "CloudWatch / GetSampledRequests metric names for the Web ACL and its 4 rules."
  value = {
    web_acl          = "${local.metric_prefix}-web-acl"
    rate_limit       = "${local.metric_prefix}-rate-limit"
    common_rules     = "${local.metric_prefix}-common-rules"
    known_bad_inputs = "${local.metric_prefix}-known-bad-inputs"
    sqli_rules       = "${local.metric_prefix}-sqli-rules"
  }
}
