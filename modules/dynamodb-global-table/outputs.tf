output "table_name" {
  description = "Name of the DynamoDB Global Table."
  value       = aws_dynamodb_table.this.name
}

output "table_arn" {
  description = "ARN of the primary DynamoDB table."
  value       = aws_dynamodb_table.this.arn
}

output "replica_regions" {
  description = "Secondary replica regions."
  value       = var.replica_regions
}
