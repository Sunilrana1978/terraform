# =============================================================
# Stack: infrastructure / staging
# Purpose: Core networking for staging environment.
# Lifecycle: Changes rarely. Mirrors prod topology.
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

  # State and remote execution managed by Terraform Enterprise.
  # Auth: TFE_TOKEN env var (CI) or ~/.terraform.d/credentials.tfrc.json (local).
  cloud {
    organization = "mycompany"
    workspaces {
      name = "myapp-infrastructure-staging"
    }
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
