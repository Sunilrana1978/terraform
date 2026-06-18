# =============================================================
# Stack: infrastructure / prod
# Purpose: Core networking for production environment.
# Lifecycle: Changes rarely. Requires senior approval.
# Owner: Platform/Cloud Engineering Team
# =============================================================

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Remote state — NEVER use local state in production
  backend "s3" {
    bucket         = "mycompany-terraform-state-prod"
    key            = "stacks/infrastructure/prod/terraform.tfstate"
    region         = "us-west-2"
    dynamodb_table = "terraform-state-lock"
    encrypt        = true
  }
}

provider "aws" {
  region = var.aws_region

  # Always tag every resource with default tags
  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      Stack       = "infrastructure"
      ManagedBy   = "terraform"
      Owner       = "platform-team"
    }
  }
}

# -------------------------------------------------------
# Networking Module
# -------------------------------------------------------
module "networking" {
  source = "../../../modules/networking"

  project     = var.project
  environment = var.environment
  vpc_cidr    = var.vpc_cidr

  availability_zones   = var.availability_zones
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  enable_nat_gateway   = true

  common_tags = local.common_tags
}
