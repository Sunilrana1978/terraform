# Terraform Enterprise Project — Best Practices Template

## Overview

This project demonstrates a production-grade Terraform setup using:
- **Modular architecture** — reusable modules for each infrastructure component
- **Separate stacks** — independent lifecycle for infrastructure, database, and application layers
- **S3 backend with DynamoDB locking** — state stored in S3, concurrent apply protection via DynamoDB
- **Environment separation** — dev / staging / prod configurations with non-overlapping VPC CIDRs
- **Policy as Code** — Sentinel policies enforced pre-apply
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
├── bootstrap/                  # One-time setup: S3 state bucket + DynamoDB lock table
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

Each stack has its own S3 state file and lifecycle. Stacks communicate exclusively via `terraform_remote_state` data sources — never via hard-coded IDs.

| Stack          | Lifecycle       | Who Applies         | S3 State Key                              |
|----------------|-----------------|---------------------|-------------------------------------------|
| infrastructure | Monthly/Rarely  | Platform/Cloud Team | `infrastructure/{env}/terraform.tfstate`  |
| database       | Weekly          | DBA / Platform Team | `database/{env}/terraform.tfstate`        |
| application    | Daily/Per PR    | App Dev Teams       | `application/{env}/terraform.tfstate`     |

---

## Quick Start

### Prerequisites
- Terraform >= 1.5.0
- AWS credentials with access to the S3 bucket and DynamoDB table
- S3 bucket `myapp-terraform-state` and DynamoDB table `myapp-terraform-locks` must exist (see [Backend Setup](#backend-setup))

### Deploy a Stack

```bash
# Example: infrastructure stack in dev
cd stacks/infrastructure/dev
terraform init          # pulls state from S3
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
| S3 key | `infrastructure/dev/terraform.tfstate` | `infrastructure/staging/terraform.tfstate` | `infrastructure/prod/terraform.tfstate` |
| VPC CIDR | `10.2.0.0/16` | `10.1.0.0/16` | `10.0.0.0/16` |
| Availability Zones | 2 | 3 | 3 |

CIDRs are non-overlapping so all three environments can be peered or connected to shared services without address conflicts.

### Database (RDS)

| Setting | dev | staging | prod |
|---|---|---|---|
| S3 key | `database/dev/terraform.tfstate` | `database/staging/terraform.tfstate` | `database/prod/terraform.tfstate` |
| Instance class | `db.t3.medium` | `db.t3.large` | `db.r6g.large` |
| Allocated storage | 20 GB | 100 GB | 500 GB |

### Application (ALB / EC2 / ASG)

| Setting | dev | staging | prod |
|---|---|---|---|
| S3 key | `application/dev/terraform.tfstate` | `application/staging/terraform.tfstate` | `application/prod/terraform.tfstate` |
| ALB deletion protection | `false` | `false` | `true` |

Database passwords are never written to `.tf` files or state. They are fetched at apply time from AWS Secrets Manager at `${project}/${environment}/db/master-password`.

---

## Backend Setup

All stacks use the S3 backend with DynamoDB state locking. A single S3 bucket holds all 9 state files under separate keys; a single DynamoDB table handles locking across all stacks.

### Backend configuration (per stack)

```hcl
terraform {
  backend "s3" {
    bucket         = "myapp-terraform-state"
    key            = "infrastructure/prod/terraform.tfstate"  # {stack}/{env}/terraform.tfstate
    region         = "us-west-2"
    dynamodb_table = "myapp-terraform-locks"
    encrypt        = true
  }
}
```

### Cross-stack remote state reads

Database and application stacks read outputs from upstream stacks via `terraform_remote_state`:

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

### One-time bootstrap

The `bootstrap/` directory is a standalone root module that creates the S3 bucket and DynamoDB table. Run it once before initialising any other stack. It uses a `local` backend (the bucket doesn't exist yet).

```bash
cd bootstrap
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

What it creates:

| Resource | Name | Notes |
|---|---|---|
| S3 bucket | `myapp-terraform-state` | Versioning on, AES256 encryption, all public access blocked, non-current versions expire after 90 days |
| DynamoDB table | `myapp-terraform-locks` | `LockID` partition key, PAY_PER_REQUEST, point-in-time recovery enabled |

After apply, run `terraform init` in each stack directory to initialise the S3 backend.

### State key layout

```
myapp-terraform-state/
├── infrastructure/
│   ├── dev/terraform.tfstate
│   ├── staging/terraform.tfstate
│   └── prod/terraform.tfstate
├── database/
│   ├── dev/terraform.tfstate
│   ├── staging/terraform.tfstate
│   └── prod/terraform.tfstate
└── application/
    ├── dev/terraform.tfstate
    ├── staging/terraform.tfstate
    └── prod/terraform.tfstate
```

---

## Naming Conventions

| Resource   | Pattern                         | Example                          |
|------------|---------------------------------|----------------------------------|
| VPC        | `{project}-{env}-vpc`           | `myapp-prod-vpc`                 |
| Subnet     | `{project}-{env}-{type}-{az}`   | `myapp-prod-private-us-west-2a`  |
| IAM Role   | `{project}-{env}-{stack}-role`  | `myapp-prod-database-role`       |
| RDS        | `{project}-{env}-{db-name}`     | `myapp-prod-users-db`            |
| S3 State Key | `{stack}/{env}/terraform.tfstate` | `infrastructure/prod/terraform.tfstate` |

---

## Documentation

- [Architecture Overview](docs/architecture.md)
- [Runbook — Deployments](docs/runbook.md)
- [Sentinel Policies](docs/sentinel-policies.md)
