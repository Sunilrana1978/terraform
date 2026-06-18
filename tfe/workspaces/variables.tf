variable "tfe_organization" {
  description = "Terraform Enterprise organization name"
  type        = string
  default     = "mycompany"
}

variable "project" {
  description = "Project name prefix used in workspace naming"
  type        = string
  default     = "myapp"
}

variable "terraform_version" {
  description = "Terraform version to pin across all managed workspaces"
  type        = string
  default     = "1.6.0"
}

variable "github_org" {
  description = "GitHub organization that owns the VCS repository"
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name (without org prefix)"
  type        = string
}

variable "vcs_oauth_token_id" {
  description = "TFE OAuth token ID for the GitHub VCS connection"
  type        = string
  sensitive   = true
}

# Three separate AWS accounts — one per environment — for blast-radius isolation.
variable "aws_account_ids" {
  description = "Map of environment name to AWS account ID"
  type        = map(string)
  # Example:
  # {
  #   dev     = "111122223333"
  #   staging = "444455556666"
  #   prod    = "777788889999"
  # }
}

variable "slack_webhook_url" {
  description = "Slack webhook URL for run notifications (optional)"
  type        = string
  sensitive   = true
  default     = ""
}
