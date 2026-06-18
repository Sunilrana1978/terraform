# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Common Commands

```bash
# Init and plan a specific stack
cd stacks/<stack>/<env>
terraform init
terraform plan -out=tfplan
terraform show tfplan          # review before applying
terraform apply tfplan

# Validate all modules
terraform -chdir=modules/networking validate
terraform -chdir=modules/database validate
terraform -chdir=modules/iam validate

# Detect drift (no changes, just refresh)
terraform plan -refresh-only

# Check for unexpected destroys before applying a DB change
terraform show tfplan | grep -A5 "will be destroyed"

# Import a resource created outside Terraform
terraform import module.networking.aws_vpc.main <vpc-id>

# Test a Sentinel policy locally
sentinel test policies/sentinel/<policy>.sentinel
```

TFE authentication: set `TFE_TOKEN` locally or `TF_TOKEN_app_terraform_io` in CI.

## Architecture

### Stack Dependency Chain

Infrastructure → Database → Application. Each layer is a separate root module with its own state. Layers communicate exclusively via `terraform_remote_state` data sources — never via hard-coded IDs. If you need a VPC ID in the application stack, read it from the infrastructure workspace's remote state.

```
infrastructure (vpc, subnets, NAT)
    └── database (RDS, reads infra outputs)
            └── application (EC2/ALB/ASG, reads infra + db outputs)
```

### Backend / Workspace Naming

All stacks use the TFE `cloud {}` backend. Workspace names follow `{project}-{stack}-{environment}` (e.g., `myapp-infrastructure-prod`). Remote state reads use `backend = "remote"` with `organization = "mycompany"` and the matching workspace name.

### TFE Workspace Management (`tfe/workspaces/`)

The `tfe` provider manages all 9 workspaces (3 stacks × 3 envs) as code. This directory is itself backed by a TFE workspace (`mycompany-tfe-workspace-mgmt`) — bootstrap that one manually first. The workspace matrix uses `setproduct(stacks, envs)` with a `for` expression to keep the config DRY. Key settings per workspace: VCS path triggers scoped to the stack's directory and relevant modules, `auto_apply = false` only for prod.

Variable sets (`tfe_variable_set`) hold per-environment AWS credentials and are bound to workspaces via `tfe_workspace_variable_set` — they are not global. Team RBAC: platform-team has `admin` on infra/database and `write` on application; app-team has `write` on application only.

### Module Interface Convention

Every module accepts `project`, `environment`, and `common_tags`. Resources are named `"${var.project}-${var.environment}-<resource>"`. The networking module validates `environment` against `["dev", "staging", "prod"]`. Modules output everything downstream stacks might need — add to `outputs.tf` rather than reading across stacks in other ways.

### Secrets Pattern

Database passwords are fetched at apply time from AWS Secrets Manager at path `${var.project}/${var.environment}/db/master-password`. They are never written to state. Do not add `password =` literals anywhere in `.tf` files.

### Sentinel Policies (`policies/sentinel/`)

Three policies run pre-apply in TFE using `tfplan/v2`. `restrict-public-s3` and `restrict-db-deletion-protection` are Hard Mandatory (cannot be overridden). `restrict-instance-types` is Soft Mandatory (privileged user can override with justification). Add new policies here and register them in the TFE UI or `sentinel.hcl`.

### CI/CD Flow

- **PR opened** → `terraform-plan.yml` detects changed stacks, runs `terraform plan` per changed stack, posts the plan as a PR comment.
- **Merge to main** → `terraform-apply.yml` applies dev automatically, then gates prod behind a GitHub environment approval.
- TFE VCS-driven runs work in parallel — a push to main also triggers TFE. The GitHub Actions and TFE runs are complementary; TFE is the source of truth for state.

### IAM Role Per Stack

The `modules/iam` module creates a least-privilege role for each stack. The trust policy's `trusted_services` variable controls who can assume the role. For TFE OIDC federation (replacing static credentials), update the assume-role policy to use a `federated` principal pointing to TFE's OIDC provider.
