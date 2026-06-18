# Terraform Enterprise Project — Best Practices Template

## Overview

This project demonstrates a production-grade Terraform Enterprise setup using:
- **Modular architecture** — reusable modules for each infrastructure component
- **Separate stacks** — independent lifecycle for infrastructure, database, and application layers
- **Remote state management** — S3 backend with DynamoDB locking
- **Environment separation** — dev / staging / prod configurations
- **Policy as Code** — Sentinel policies for governance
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
├── policies/
│   └── sentinel/               # Terraform Enterprise policy-as-code
│
├── docs/                       # Architecture and runbook documentation
│
└── .github/workflows/          # CI/CD pipeline definitions
```

---

## Stack Separation Philosophy

| Stack          | Lifecycle       | Who Applies         | State File Location                        |
|----------------|-----------------|---------------------|--------------------------------------------|
| infrastructure | Monthly/Rarely  | Platform/Cloud Team | s3://tf-state/infrastructure/{env}.tfstate |
| database       | Weekly          | DBA / Platform Team | s3://tf-state/database/{env}.tfstate       |
| application    | Daily/Per PR    | App Dev Teams       | s3://tf-state/application/{env}.tfstate    |

> **Key principle:** Stacks communicate via **remote state data sources**, not hard-coded values.

---

## Quick Start

### Prerequisites
- Terraform >= 1.5.0
- AWS CLI configured
- Terraform Enterprise token set as `TFE_TOKEN` environment variable

### Deploy Infrastructure Stack (dev)
```bash
cd stacks/infrastructure/dev
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

### Deploy Database Stack (dev)
```bash
cd stacks/database/dev
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

### Deploy Application Stack (dev)
```bash
cd stacks/application/dev
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

---

## Remote State Configuration

All stacks use S3 remote state with DynamoDB locking:

```hcl
terraform {
  backend "s3" {
    bucket         = "my-company-terraform-state"
    key            = "stacks/infrastructure/dev/terraform.tfstate"
    region         = "us-west-2"
    dynamodb_table = "terraform-state-lock"
    encrypt        = true
  }
}
```

---

## Naming Conventions

| Resource    | Pattern                            | Example                     |
|-------------|------------------------------------|-----------------------------|
| VPC         | {project}-{env}-vpc                | myapp-prod-vpc              |
| Subnet      | {project}-{env}-{type}-{az}        | myapp-prod-private-us-west-2a |
| IAM Role    | {project}-{env}-{stack}-role       | myapp-prod-database-role    |
| S3 Bucket   | {project}-{env}-{purpose}          | myapp-prod-app-assets       |
| RDS         | {project}-{env}-{db-name}          | myapp-prod-users-db         |

---

## Documentation

- [Architecture Overview](docs/architecture.md)
- [Module Usage Guide](docs/modules.md)
- [Runbook — Deployments](docs/runbook.md)
- [Sentinel Policies](docs/sentinel-policies.md)
# terraform
# terraform
