variable "name" {
  description = "Short resource name prefix."
  type        = string
}

variable "parent_domain" {
  description = "Parent domain hosted in Cloudflare (e.g. example.com)."
  type        = string
}

variable "public_subdomain" {
  description = "Subdomain delegated from Cloudflare to Route 53 (e.g. lat -> lat.example.com)."
  type        = string
}

variable "enable_cloudflare_delegation" {
  description = "When true, automatically create 4 NS records in Cloudflare delegating public_subdomain to Route 53."
  type        = bool
  default     = true
}

variable "cloudflare_zone_id" {
  description = "Cloudflare Zone ID for parent_domain (required when enable_cloudflare_delegation = true)."
  type        = string
  default     = null

  validation {
    condition     = !var.enable_cloudflare_delegation || (var.cloudflare_zone_id != null && length(trimspace(var.cloudflare_zone_id)) > 0)
    error_message = "cloudflare_zone_id must be set when enable_cloudflare_delegation is true."
  }
}

variable "ns_ttl" {
  description = "TTL in seconds for Cloudflare NS delegation records."
  type        = number
  default     = 300
}

variable "tags" {
  description = "Additional tags applied to the Route 53 public hosted zone."
  type        = map(string)
  default     = {}
}
