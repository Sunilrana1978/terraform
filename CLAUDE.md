# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Common Commands

```bash
# Bootstrap — run once before any stack (creates S3 bucket + DynamoDB table)
cd bootstrap
terraform init && terraform apply

# Init and plan a specific stack
cd stacks/<stack>/<env>        # e.g. stacks/infrastructure/dev
terraform init
terraform plan -out=tfplan
terraform show tfplan          # always review before applying
terraform apply tfplan

# Validate a module
terraform -chdir=modules/networking validate
terraform -chdir=modules/database validate
terraform -chdir=modules/iam validate

# Detect drift without making changes
terraform plan -refresh-only

# Check for unexpected destroys before applying
terraform show tfplan | grep -A5 "will be destroyed"

# Import a resource created outside Terraform
terraform import module.networking.aws_vpc.main <vpc-id>

# Test a Sentinel policy locally
sentinel test policies/sentinel/<policy>.sentinel
```

AWS credentials are provided via GitHub Actions OIDC (`role-to-assume`) or locally via environment variables / AWS profile. No TFE token is needed.

## Architecture

### Stack Dependency Chain

Three stacks, each a separate root module with independent S3 state. Always apply in this order:

```
bootstrap/               (S3 bucket + DynamoDB table — run once)
stacks/infrastructure/   (VPC, subnets, NAT)
    └── stacks/database/ (RDS — reads infra remote state)
            └── stacks/application/ (ALB/EC2/ASG — reads infra + db remote state)
```

Stacks communicate exclusively via `terraform_remote_state` data sources — never via hard-coded IDs. Each stack/env combination has its own state file in S3.

### Backend Configuration

All stacks use the S3 backend. State key pattern: `{stack}/{env}/terraform.tfstate`. A single bucket (`myapp-terraform-state`) holds all 9 state files; a single DynamoDB table (`myapp-terraform-locks`) handles locking.

Cross-stack remote state reads use `backend = "s3"` pointing to the upstream stack's key:

```hcl
data "terraform_remote_state" "infrastructure" {
  backend = "s3"
  config = {
    bucket = "myapp-terraform-state"
    key    = "infrastructure/dev/terraform.tfstate"
    region = "us-west-2"
  }
}
```

### Environment Differences

| | dev | staging | prod |
|---|---|---|---|
| VPC CIDR | `10.2.0.0/16` | `10.1.0.0/16` | `10.0.0.0/16` |
| AZs | 2 | 3 | 3 |
| DB instance | `db.t3.medium` | `db.t3.large` | `db.r6g.large` |
| ALB deletion protection | off | off | on |

CIDRs are non-overlapping to allow cross-environment peering.

### Module Interface Convention

Every module accepts `project`, `environment`, and `common_tags`. Resources are named `"${var.project}-${var.environment}-<resource>"`. The networking module validates `environment` against `["dev", "staging", "prod"]`. Add outputs to `outputs.tf` rather than reading across stacks in other ways — downstream stacks read everything they need via remote state.

### Secrets Pattern

Database passwords are fetched at apply time from AWS Secrets Manager at `${var.project}/${var.environment}/db/master-password`. They are never written to state. Do not add `password =` literals anywhere in `.tf` files.

### Sentinel Policies (`policies/sentinel/`)

Three policies run pre-apply using `tfplan/v2`:
- `restrict-public-s3` — Hard Mandatory
- `restrict-db-deletion-protection` — Hard Mandatory
- `restrict-instance-types` — Soft Mandatory (can be overridden with justification)

Hard Mandatory policies cannot be overridden. Register new policies in `sentinel.hcl`.

### CI/CD Flow

- **PR opened** → `terraform-plan.yml` detects changed stack directories, runs `terraform plan` per changed stack in parallel, posts the plan output as a PR comment.
- **Merge to main** → `terraform-apply.yml` auto-applies `stacks/application/dev`, then gates `stacks/application/prod` behind a GitHub environment approval.
- Both workflows authenticate to AWS via GitHub Actions OIDC (`role-to-assume` in each job). Required secrets: `AWS_ACCOUNT_ID_DEV`, `AWS_ACCOUNT_ID_PROD`.

### IAM Role Per Stack

`modules/iam` creates a least-privilege role for each stack. The `trusted_services` variable in the trust policy controls who can assume the role. GitHub Actions uses OIDC federation — the assume-role policy uses a `federated` principal pointing to the GitHub OIDC provider rather than static credentials.
