variable "project" {
  description = "Project name used in default tags"
  type        = string
  default     = "myapp"
}

variable "aws_region" {
  description = "AWS region where the bucket and table are created"
  type        = string
  default     = "us-west-2"
}

variable "state_bucket_name" {
  description = "Globally unique name for the S3 bucket that holds Terraform state"
  type        = string
  default     = "myapp-terraform-state"
}

variable "lock_table_name" {
  description = "Name of the DynamoDB table used for state locking"
  type        = string
  default     = "myapp-terraform-locks"
}

variable "force_destroy" {
  description = "Allow the S3 bucket to be destroyed even if it contains state files. Keep false in production."
  type        = bool
  default     = false
}
