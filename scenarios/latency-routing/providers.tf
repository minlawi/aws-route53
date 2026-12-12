provider "aws" {
  region  = var.aws_region
  profile = var.aws_profile

  default_tags {
    tags = local.common_tags
  }
}

provider "aws" {
  alias   = "secondary"
  region  = var.secondary_aws_region
  profile = var.aws_profile

  default_tags {
    tags = local.common_tags
  }
}

# Reads CLOUDFLARE_API_TOKEN from the environment (e.g. $env:CLOUDFLARE_API_TOKEN).
provider "cloudflare" {}
