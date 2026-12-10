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
