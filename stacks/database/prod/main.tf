# =============================================================
# Stack: database / prod
# Purpose: RDS and related DB infrastructure for production.
# Lifecycle: Weekly or as needed. DBA approval required.
# Owner: DBA / Platform Team
#
# NOTE: This stack reads infrastructure outputs via remote
#       state — no hard-coded VPC IDs or subnet IDs.
# =============================================================

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket         = "mycompany-terraform-state-prod"
    key            = "stacks/database/prod/terraform.tfstate"
    region         = "us-west-2"
    dynamodb_table = "terraform-state-lock"
    encrypt        = true
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      Stack       = "database"
      ManagedBy   = "terraform"
      Owner       = "dba-team"
    }
  }
}

# =============================================================
# Read outputs from the infrastructure stack via remote state
# This is how stacks communicate without coupling
# =============================================================
data "terraform_remote_state" "infrastructure" {
  backend = "s3"
  config = {
    bucket = "mycompany-terraform-state-prod"
    key    = "stacks/infrastructure/prod/terraform.tfstate"
    region = "us-west-2"
  }
}

locals {
  vpc_id             = data.terraform_remote_state.infrastructure.outputs.vpc_id
  private_subnet_ids = data.terraform_remote_state.infrastructure.outputs.private_subnet_ids

  common_tags = {
    Project     = var.project
    Environment = var.environment
    Stack       = "database"
    ManagedBy   = "terraform"
  }
}

# Security group for the database (only allows app tier inbound)
resource "aws_security_group" "db" {
  name        = "${var.project}-${var.environment}-db-sg"
  description = "Security group for RDS database"
  vpc_id      = local.vpc_id

  ingress {
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = [data.terraform_remote_state.infrastructure.outputs.vpc_cidr]
    description = "Allow PostgreSQL from within VPC only"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound"
  }

  tags = merge(local.common_tags, { Name = "${var.project}-${var.environment}-db-sg" })
}

# IAM role for RDS Enhanced Monitoring
resource "aws_iam_role" "rds_monitoring" {
  name               = "${var.project}-${var.environment}-rds-monitoring-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "monitoring.rds.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "rds_monitoring" {
  role       = aws_iam_role.rds_monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}

# Database Module
module "database" {
  source = "../../../modules/database"

  project     = var.project
  environment = var.environment
  db_name     = var.db_name
  db_username = var.db_username

  engine           = "postgres"
  engine_version   = "15.4"
  instance_class   = var.db_instance_class
  allocated_storage = var.allocated_storage

  private_subnet_ids  = local.private_subnet_ids
  security_group_id   = aws_security_group.db.id
  monitoring_role_arn = aws_iam_role.rds_monitoring.arn

  common_tags = local.common_tags
}
