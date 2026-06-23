# =============================================================
# Bootstrap: S3 state bucket + DynamoDB lock table
# Purpose: One-time setup of the remote backend infrastructure
#          that all other stacks depend on.
# Lifecycle: Run once per AWS account. State is stored locally.
# Owner: Platform/Cloud Engineering Team
#
# Usage:
#   cd bootstrap
#   terraform init
#   terraform apply
# =============================================================

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Local backend intentional — this module creates the S3 bucket
  # that all other stacks use as their backend. Commit the generated
  # terraform.tfstate file to a secure location or back it up manually.
  backend "local" {}
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform"
      Stack     = "bootstrap"
      Owner     = "platform-team"
    }
  }
}

# =============================================================
# S3 Bucket — Terraform state storage
# =============================================================

resource "aws_s3_bucket" "state" {
  bucket = var.state_bucket_name

  # Allow destroy only if explicitly enabled — protects against
  # accidental deletion of all Terraform state.
  force_destroy = var.force_destroy

  tags = { Name = var.state_bucket_name }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket = aws_s3_bucket.state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Expire non-current state versions after 90 days to control storage cost
# while still retaining a meaningful rollback window.
resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  depends_on = [aws_s3_bucket_versioning.state]

  rule {
    id     = "expire-old-state-versions"
    status = "Enabled"

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

# =============================================================
# DynamoDB Table — state locking
# =============================================================

resource "aws_dynamodb_table" "locks" {
  name         = var.lock_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }

  # Protects lock state from accidental data loss
  point_in_time_recovery {
    enabled = true
  }

  tags = { Name = var.lock_table_name }
}
