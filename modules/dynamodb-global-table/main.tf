data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

resource "aws_dynamodb_table" "this" {
  name             = var.table_name
  billing_mode     = "PAY_PER_REQUEST"
  hash_key         = "id"
  stream_enabled   = true
  stream_view_type = "NEW_AND_OLD_IMAGES"

  attribute {
    name = "id"
    type = "S"
  }

  server_side_encryption {
    enabled = true
  }

  dynamic "replica" {
    for_each = toset(var.replica_regions)
    content {
      region_name = replica.value
    }
  }

  tags = { Name = var.table_name }
}

locals {
  all_regions = distinct(concat([data.aws_region.current.region], var.replica_regions))
  table_arns = [
    for r in local.all_regions :
    "arn:aws:dynamodb:${r}:${data.aws_caller_identity.current.account_id}:table/${aws_dynamodb_table.this.name}"
  ]
}

data "aws_iam_policy_document" "counter_rw" {
  count = var.attach_to_role ? 1 : 0

  statement {
    sid    = "DynamoDBCounterReadWrite"
    effect = "Allow"
    actions = [
      "dynamodb:GetItem",
      "dynamodb:UpdateItem",
    ]
    resources = local.table_arns
  }
}

resource "aws_iam_policy" "counter_rw" {
  count = var.attach_to_role ? 1 : 0

  name_prefix = "${var.table_name}-rw-"
  description = "Least-privilege GetItem/UpdateItem access to ${var.table_name} Global Table replicas"
  policy      = data.aws_iam_policy_document.counter_rw[0].json
}

resource "aws_iam_role_policy_attachment" "counter_rw" {
  count = var.attach_to_role ? 1 : 0

  role       = var.attach_to_role_name
  policy_arn = aws_iam_policy.counter_rw[0].arn
}
