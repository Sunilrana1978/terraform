# Terraform Enterprise Project — Best Practices Template

## Overview

This project demonstrates a production-grade Terraform Enterprise setup using:
- **Modular architecture** — reusable modules for each infrastructure component
- **Separate stacks** — independent lifecycle for infrastructure, database, and application layers
- **TFE `cloud` backend** — state and remote execution managed by Terraform Enterprise
- **Workspace-as-code** — all TFE workspaces provisioned and governed via the `tfe` provider
- **Environment separation** — dev / staging / prod configurations
- **Policy as Code** — Sentinel policies enforced pre-apply in TFE
- **Least-privilege IAM** — separate service roles per stack
- **CI/CD integration** — GitHub Actions for plan/apply workflows

---

## Project Structure

```
terraform-enterprise-project/
├── modules/                    # Reusable child modules
│   ├── networking/             # VPC, subnets, route tables, NAT gateway
│   ├── compute/                # EC2, Auto Scaling Groups, Launch Templates
│   ├── database/               # RDS, parameter groups, subnet groups
│   ├── security/               # Security groups, NACLs
│   └── iam/                    # IAM roles, policies, instance profiles
│
├── stacks/                     # Separate root modules per lifecycle boundary
│   ├── infrastructure/         # VPC, networking — changes rarely
│   │   ├── dev/
│   │   ├── staging/
│   │   └── prod/
│   ├── database/               # RDS, caches — changes occasionally
│   │   ├── dev/
│   │   ├── staging/
│   │   └── prod/
│   └── application/            # EC2, ALB, ASG — changes frequently
│       ├── dev/
│       ├── staging/
│       └── prod/
│
├── tfe/
│   └── workspaces/             # TFE workspace design — managed via tfe provider
│
├── policies/
│   └── sentinel/               # Terraform Enterprise policy-as-code
│
├── docs/                       # Architecture and runbook documentation
│
└── .github/workflows/          # CI/CD pipeline definitions
```

---

## Stack Separation Philosophy

Each stack has its own TFE workspace and state. Stacks communicate exclusively via `terraform_remote_state` data sources — never via hard-coded IDs.

| Stack          | Lifecycle       | Who Applies         | TFE Workspace                    |
|----------------|-----------------|---------------------|----------------------------------|
| infrastructure | Monthly/Rarely  | Platform/Cloud Team | `myapp-infrastructure-{env}`     |
| database       | Weekly          | DBA / Platform Team | `myapp-database-{env}`           |
| application    | Daily/Per PR    | App Dev Teams       | `myapp-application-{env}`        |

---

## Quick Start

### Prerequisites
- Terraform >= 1.5.0
- TFE token: set `TFE_TOKEN` locally, or `TF_TOKEN_app_terraform_io` in CI

### Deploy a Stack

```bash
# Example: infrastructure stack in dev
cd stacks/infrastructure/dev
terraform init          # authenticates to TFE and pulls state
terraform plan -out=tfplan
terraform show tfplan   # always review before applying
terraform apply tfplan
```

Deploy stacks in dependency order: **infrastructure → database → application**.

---

## Environment Configuration

Each environment directory is a fully independent root module with its own backend, state, and variable defaults. The key differences across environments:

### Infrastructure (VPC / Networking)

| Setting | dev | staging | prod |
|---|---|---|---|
| Workspace | `myapp-infrastructure-dev` | `myapp-infrastructure-staging` | `myapp-infrastructure-prod` |
| VPC CIDR | `10.2.0.0/16` | `10.1.0.0/16` | `10.0.0.0/16` |
| Availability Zones | 2 | 3 | 3 |

CIDRs are non-overlapping so all three environments can be peered or connected to shared services without address conflicts.

### Database (RDS)

| Setting | dev | staging | prod |
|---|---|---|---|
| Workspace | `myapp-database-dev` | `myapp-database-staging` | `myapp-database-prod` |
| Instance class | `db.t3.medium` | `db.t3.large` | `db.r6g.large` |
| Allocated storage | 20 GB | 100 GB | 500 GB |

### Application (ALB / EC2 / ASG)

| Setting | dev | staging | prod |
|---|---|---|---|
| Workspace | `myapp-application-dev` | `myapp-application-staging` | `myapp-application-prod` |
| ALB deletion protection | `false` | `false` | `true` |

Database passwords are never written to `.tf` files or state. They are fetched at apply time from AWS Secrets Manager at `${project}/${environment}/db/master-password`.

---

## TFE Backend Configuration

All stacks use the `cloud` backend. State and remote execution are handled by Terraform Enterprise — no S3 bucket or DynamoDB table required.

```hcl
terraform {
  cloud {
    organization = "mycompany"
    workspaces {
      name = "myapp-infrastructure-prod"   # {project}-{stack}-{environment}
    }
  }
}
```

Cross-stack remote state reads use the `remote` backend type:

```hcl
data "terraform_remote_state" "infrastructure" {
  backend = "remote"
  config = {
    organization = "mycompany"
    workspaces = {
      name = "myapp-infrastructure-dev"
    }
  }
}
```

---

## TFE Workspace Design (`tfe/workspaces/`)

All nine workspaces (3 stacks × 3 environments) are provisioned and governed as Terraform code using the `hashicorp/tfe` provider. This ensures workspace configuration is version-controlled, auditable, and consistent.

### What is managed as code

| Resource | Purpose |
|---|---|
| `tfe_workspace` | Creates all 9 workspaces with VCS integration and path-scoped triggers |
| `tfe_variable_set` | Per-environment AWS credential sets (dev / staging / prod) |
| `tfe_workspace_variable_set` | Binds credential sets only to workspaces in the matching environment |
| `tfe_team_access` | RBAC — controls who can plan/apply each workspace |
| `tfe_notification_configuration` | Slack alerts for failed runs and pending approvals |

### Workspace settings by environment

| Setting | dev / staging | prod |
|---|---|---|
| `auto_apply` | `true` — applies immediately after a successful plan | `false` — requires manual approval in TFE UI |
| `execution_mode` | `remote` | `remote` |
| VCS trigger | Scoped to `stacks/{stack}/{env}` and `modules/{stack}` | Same |

### Variable sets (credential isolation)

Each environment has its own `tfe_variable_set` holding `AWS_ACCOUNT_ID` and `AWS_DEFAULT_REGION` as sensitive environment variables. These are scoped to workspaces in that environment only — dev credentials cannot reach prod workspaces.

```
aws-credentials-dev     → myapp-*-dev workspaces
aws-credentials-staging → myapp-*-staging workspaces
aws-credentials-prod    → myapp-*-prod workspaces
```

### Team access (RBAC)

| Team | infrastructure / database | application |
|---|---|---|
| `platform-team` | `admin` | `write` |
| `app-team` | `read` | `write` |

### Bootstrap

The `mycompany-tfe-workspace-mgmt` workspace must be created once manually in TFE. After that, `tfe/workspaces/` manages itself and all other workspaces.

```bash
cd tfe/workspaces
terraform init
terraform plan -out=tfplan
terraform apply tfplan   # provisions all 9 workspaces
```

---

## Naming Conventions

| Resource   | Pattern                         | Example                          |
|------------|---------------------------------|----------------------------------|
| VPC        | `{project}-{env}-vpc`           | `myapp-prod-vpc`                 |
| Subnet     | `{project}-{env}-{type}-{az}`   | `myapp-prod-private-us-west-2a`  |
| IAM Role   | `{project}-{env}-{stack}-role`  | `myapp-prod-database-role`       |
| RDS        | `{project}-{env}-{db-name}`     | `myapp-prod-users-db`            |
| TFE Workspace | `{project}-{stack}-{env}`    | `myapp-infrastructure-prod`      |

---

## Documentation

- [Architecture Overview](docs/architecture.md)
- [Runbook — Deployments](docs/runbook.md)
- [Sentinel Policies](docs/sentinel-policies.md)
