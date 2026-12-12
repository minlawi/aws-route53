terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.14"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.30"
    }
  }

  # Optional: isolated remote state with native S3 locking (Terraform >= 1.10).
  # backend "s3" {
  #   bucket       = "my-terraform-state-bucket"
  #   key          = "scenarios/geolocation-routing/terraform.tfstate"
  #   region       = "ap-southeast-1"
  #   encrypt      = true
  #   use_lockfile = true
  # }
}
