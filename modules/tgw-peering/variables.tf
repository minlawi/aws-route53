variable "name" {
  description = "Resource name prefix for peering attachments."
  type        = string
}

variable "primary_region" {
  description = "AWS region of the primary Transit Gateway."
  type        = string
}

variable "secondary_region" {
  description = "AWS region of the secondary Transit Gateway."
  type        = string
}

variable "primary_tgw_id" {
  description = "Primary Transit Gateway ID."
  type        = string
}

variable "secondary_tgw_id" {
  description = "Secondary Transit Gateway ID."
  type        = string
}

variable "primary_tgw_route_table_id" {
  description = "Custom route table ID of the primary Transit Gateway."
  type        = string
}

variable "secondary_tgw_route_table_id" {
  description = "Custom route table ID of the secondary Transit Gateway."
  type        = string
}

variable "primary_peering_cidrs" {
  description = "Destination CIDRs routed from the primary TGW route table over peering to the secondary TGW."
  type        = list(string)
  default     = []
}

variable "secondary_peering_cidrs" {
  description = "Destination CIDRs routed from the secondary TGW route table over peering to the primary TGW."
  type        = list(string)
  default     = []
}
