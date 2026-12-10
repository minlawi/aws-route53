variable "name" {
  description = "Resource name prefix for the Transit Gateway and its route table."
  type        = string
}

variable "description" {
  description = "Description of the Transit Gateway."
  type        = string
  default     = "Transit Gateway"
}

variable "amazon_side_asn" {
  description = "Private ASN for the Amazon side of the Transit Gateway."
  type        = number
  default     = 64512
}

variable "vpc_attachments" {
  description = "Map of VPC attachments and the VPC route-table entries pointing to this TGW (use static keys for vpc_route_tables)."
  type = map(object({
    vpc_id           = string
    subnet_ids       = list(string)
    vpc_route_tables = map(string)
    vpc_route_cidrs  = list(string)
  }))
}

variable "static_routes" {
  description = "Static routes in the TGW route table pointing to local VPC attachments."
  type = map(object({
    destination_cidr_block = string
    attachment_key         = string
  }))
  default = {}
}
