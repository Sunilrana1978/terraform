# =============================================================
# Stack: application / dev
# Purpose: EC2 / ASG / ALB for the application tier (dev env).
# Lifecycle: Frequent — daily or per feature branch.
# Owner: Application Dev Teams
#
# Reads from both infrastructure and database stacks
# via remote state to get VPC and DB connection info.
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
    bucket         = "mycompany-terraform-state-dev"
    key            = "stacks/application/dev/terraform.tfstate"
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
      Stack       = "application"
      ManagedBy   = "terraform"
      Owner       = "app-team"
    }
  }
}

# =============================================================
# Read from infrastructure stack
# =============================================================
data "terraform_remote_state" "infrastructure" {
  backend = "s3"
  config = {
    bucket = "mycompany-terraform-state-dev"
    key    = "stacks/infrastructure/dev/terraform.tfstate"
    region = "us-west-2"
  }
}

# =============================================================
# Read from database stack to get DB endpoint
# =============================================================
data "terraform_remote_state" "database" {
  backend = "s3"
  config = {
    bucket = "mycompany-terraform-state-dev"
    key    = "stacks/database/dev/terraform.tfstate"
    region = "us-west-2"
  }
}

locals {
  vpc_id             = data.terraform_remote_state.infrastructure.outputs.vpc_id
  public_subnet_ids  = data.terraform_remote_state.infrastructure.outputs.public_subnet_ids
  private_subnet_ids = data.terraform_remote_state.infrastructure.outputs.private_subnet_ids
  db_endpoint        = data.terraform_remote_state.database.outputs.db_endpoint

  common_tags = {
    Project     = var.project
    Environment = var.environment
    Stack       = "application"
    ManagedBy   = "terraform"
  }
}

# ALB Security Group
resource "aws_security_group" "alb" {
  name        = "${var.project}-${var.environment}-alb-sg"
  description = "Security group for Application Load Balancer"
  vpc_id      = local.vpc_id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "HTTP from anywhere"
  }

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "HTTPS from anywhere"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, { Name = "${var.project}-${var.environment}-alb-sg" })
}

# Application Load Balancer
resource "aws_lb" "main" {
  name               = "${var.project}-${var.environment}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = local.public_subnet_ids

  # In dev, deletion protection is off for easy cleanup
  enable_deletion_protection = false

  tags = merge(local.common_tags, { Name = "${var.project}-${var.environment}-alb" })
}

resource "aws_lb_target_group" "app" {
  name        = "${var.project}-${var.environment}-tg"
  port        = 8080
  protocol    = "HTTP"
  vpc_id      = local.vpc_id
  target_type = "instance"

  health_check {
    enabled             = true
    healthy_threshold   = 2
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 30
    path                = "/health"
    matcher             = "200"
  }
}

# Store the DB endpoint in SSM so the app can read it at runtime
resource "aws_ssm_parameter" "db_endpoint" {
  name  = "/${var.project}/${var.environment}/db/endpoint"
  type  = "String"
  value = local.db_endpoint

  tags = local.common_tags
}
