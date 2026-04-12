terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }

  # -----------------------------------------------------------------------
  # configure to store state remotely .
  # -----------------------------------------------------------------------
   backend "s3" {
     bucket         = "myapp-production-tfstate-003021232742"
     key            = "2tier-app/production/terraform.tfstate"
     region         = "us-east-1"
     dynamodb_table = "terraform-state-lock"
     encrypt        = true
   }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.common_tags
  }
}
