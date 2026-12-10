variable "table_name" {
  description = "Name of the DynamoDB Global Table."
  type        = string
}

variable "replica_regions" {
  description = "Secondary AWS regions to replicate this Global Table into."
  type        = list(string)
  default     = []
}

variable "attach_to_role_name" {
  description = "Optional IAM role name to attach a least-privilege GetItem/UpdateItem policy for this table and its replicas."
  type        = string
  default     = null
}

variable "attach_to_role" {
  description = "Whether to create and attach the least-privilege DynamoDB IAM policy to attach_to_role_name (kept as a static bool so count is known at plan time)."
  type        = bool
  default     = false
}
