data "aws_region" "current" {}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

locals {
  log_group_name = "aws-waf-logs-${var.name}"
  metric_prefix  = replace(var.name, "/[^0-9A-Za-z_-]/", "-")
}

#------------------------------------------------------------------------------
# Regional AWS WAFv2 Web ACL
#------------------------------------------------------------------------------
resource "aws_wafv2_web_acl" "this" {
  name        = "${var.name}-web-acl"
  description = var.description
  scope       = "REGIONAL"

  default_action {
    allow {}
  }

  dynamic "rule" {
    for_each = var.enable_rate_limit ? [1] : []

    content {
      name     = "RateLimitPerIP"
      priority = 10

      action {
        dynamic "count" {
          for_each = var.count_mode_only ? [1] : []
          content {}
        }

        dynamic "block" {
          for_each = var.count_mode_only ? [] : [1]
          content {
            custom_response {
              response_code = var.rate_limit_response_code
            }
          }
        }
      }

      statement {
        rate_based_statement {
          limit                 = var.rate_limit
          evaluation_window_sec = var.rate_limit_window_sec
          aggregate_key_type    = "IP"

          dynamic "scope_down_statement" {
            for_each = var.rate_limit_exempt_uri_prefix != "" ? [var.rate_limit_exempt_uri_prefix] : []

            content {
              not_statement {
                statement {
                  byte_match_statement {
                    positional_constraint = "STARTS_WITH"
                    search_string         = lower(scope_down_statement.value)

                    field_to_match {
                      uri_path {}
                    }

                    text_transformation {
                      priority = 0
                      type     = "LOWERCASE"
                    }
                  }
                }
              }
            }
          }
        }
      }

      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name                = "${local.metric_prefix}-rate-limit"
        sampled_requests_enabled   = true
      }
    }
  }

  dynamic "rule" {
    for_each = var.enable_common_rule_set ? [1] : []

    content {
      name     = "AWSManagedRulesCommonRuleSet"
      priority = 20

      override_action {
        dynamic "count" {
          for_each = var.count_mode_only ? [1] : []
          content {}
        }

        dynamic "none" {
          for_each = var.count_mode_only ? [] : [1]
          content {}
        }
      }

      statement {
        managed_rule_group_statement {
          name        = "AWSManagedRulesCommonRuleSet"
          vendor_name = "AWS"

          dynamic "rule_action_override" {
            for_each = var.count_mode_only ? toset([]) : toset(var.common_rule_set_count_overrides)

            content {
              name = rule_action_override.value
              action_to_use {
                count {}
              }
            }
          }
        }
      }

      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name                = "${local.metric_prefix}-common-rules"
        sampled_requests_enabled   = true
      }
    }
  }

  dynamic "rule" {
    for_each = var.enable_known_bad_inputs_rule_set ? [1] : []

    content {
      name     = "AWSManagedRulesKnownBadInputsRuleSet"
      priority = 30

      override_action {
        dynamic "count" {
          for_each = var.count_mode_only ? [1] : []
          content {}
        }

        dynamic "none" {
          for_each = var.count_mode_only ? [] : [1]
          content {}
        }
      }

      statement {
        managed_rule_group_statement {
          name        = "AWSManagedRulesKnownBadInputsRuleSet"
          vendor_name = "AWS"
        }
      }

      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name                = "${local.metric_prefix}-known-bad-inputs"
        sampled_requests_enabled   = true
      }
    }
  }

  dynamic "rule" {
    for_each = var.enable_sqli_rule_set ? [1] : []

    content {
      name     = "AWSManagedRulesSQLiRuleSet"
      priority = 40

      override_action {
        dynamic "count" {
          for_each = var.count_mode_only ? [1] : []
          content {}
        }

        dynamic "none" {
          for_each = var.count_mode_only ? [] : [1]
          content {}
        }
      }

      statement {
        managed_rule_group_statement {
          name        = "AWSManagedRulesSQLiRuleSet"
          vendor_name = "AWS"
        }
      }

      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name                = "${local.metric_prefix}-sqli-rules"
        sampled_requests_enabled   = true
      }
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${local.metric_prefix}-web-acl"
    sampled_requests_enabled   = true
  }

  tags = merge(
    { Name = "${var.name}-web-acl" },
    var.tags,
  )
}

#------------------------------------------------------------------------------
# Resource Associations (Internal ALB, API Gateway, etc.)
#------------------------------------------------------------------------------
resource "aws_wafv2_web_acl_association" "this" {
  for_each = var.associated_resource_arns

  resource_arn = each.value
  web_acl_arn  = aws_wafv2_web_acl.this.arn
}

#------------------------------------------------------------------------------
# KMS-Encrypted CloudWatch Logs for AWS WAF
#------------------------------------------------------------------------------
data "aws_iam_policy_document" "waf_logs_kms" {
  count = var.enable_logging ? 1 : 0

  statement {
    sid       = "EnableRootPermissions"
    effect    = "Allow"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }

  statement {
    sid    = "AllowCloudWatchLogsEncryption"
    effect = "Allow"
    actions = [
      "kms:Encrypt*",
      "kms:Decrypt*",
      "kms:ReEncrypt*",
      "kms:GenerateDataKey*",
      "kms:Describe*",
    ]
    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["logs.${data.aws_region.current.region}.amazonaws.com"]
    }

    condition {
      test     = "ArnLike"
      variable = "kms:EncryptionContext:aws:logs:arn"
      values   = ["arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:${local.log_group_name}"]
    }
  }
}

resource "aws_kms_key" "waf_logs" {
  count = var.enable_logging ? 1 : 0

  description             = "KMS key encrypting AWS WAF logs for ${var.name}"
  deletion_window_in_days = var.kms_deletion_window_in_days
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.waf_logs_kms[0].json

  tags = merge(
    { Name = "${var.name}-waf-logs-kms" },
    var.tags,
  )
}

resource "aws_kms_alias" "waf_logs" {
  count = var.enable_logging ? 1 : 0

  name          = "alias/${var.name}-waf-logs"
  target_key_id = aws_kms_key.waf_logs[0].key_id
}

resource "aws_cloudwatch_log_group" "waf" {
  count = var.enable_logging ? 1 : 0

  name              = local.log_group_name
  retention_in_days = var.log_retention_days
  kms_key_id        = aws_kms_key.waf_logs[0].arn

  tags = merge(
    { Name = local.log_group_name },
    var.tags,
  )

  depends_on = [aws_kms_key.waf_logs]
}

data "aws_iam_policy_document" "waf_logs_resource_policy" {
  count = var.enable_logging ? 1 : 0

  statement {
    sid    = "AWSLogDeliveryWrite"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = ["${aws_cloudwatch_log_group.waf[0].arn}:log-stream:*"]

    principals {
      type        = "Service"
      identifiers = ["delivery.logs.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*"]
    }
  }
}

resource "aws_cloudwatch_log_resource_policy" "waf" {
  count = var.enable_logging ? 1 : 0

  policy_name     = "${var.name}-waf-logs-policy"
  policy_document = data.aws_iam_policy_document.waf_logs_resource_policy[0].json
}

resource "aws_wafv2_web_acl_logging_configuration" "this" {
  count = var.enable_logging ? 1 : 0

  resource_arn            = aws_wafv2_web_acl.this.arn
  log_destination_configs = [trimsuffix(aws_cloudwatch_log_group.waf[0].arn, ":*")]

  dynamic "redacted_fields" {
    for_each = toset([for h in var.redacted_headers : lower(h)])

    content {
      single_header {
        name = redacted_fields.value
      }
    }
  }

  depends_on = [aws_cloudwatch_log_resource_policy.waf]
}
