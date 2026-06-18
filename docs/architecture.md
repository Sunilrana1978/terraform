# Architecture Overview

## Stack Dependency Flow

```
┌─────────────────────────────────────────────────────────────┐
│                    infrastructure stack                      │
│         VPC · Subnets · NAT Gateway · Route Tables          │
│              State: s3://tf-state/{env}/infra               │
└────────────────────────┬────────────────────────────────────┘
                         │ outputs via remote state
           ┌─────────────▼──────────────┐
           │      database stack         │
           │  RDS · Subnet Groups · SGs  │
           │  State: s3://tf-state/{env}/db │
           └─────────────┬──────────────┘
                         │ outputs via remote state
           ┌─────────────▼──────────────┐
           │     application stack       │
           │  EC2 · ALB · ASG · SSM     │
           │  State: s3://tf-state/{env}/app │
           └────────────────────────────┘
```

## Key Design Decisions

### 1. Separate Stacks = Separate Lifecycles
Each stack has its own state file. You can deploy the application stack 10 times a day without ever touching the database or networking stacks.

### 2. Remote State Communication
Stacks share data through `terraform_remote_state` data sources — not through hard-coded values. This means if the VPC CIDR changes, downstream stacks automatically pick up the new value on their next plan.

### 3. One IAM Role Per Stack
The infrastructure stack uses a role that can manage VPCs and subnets. The database stack uses a role that can only manage RDS, security groups, and its own state. No role has more than it needs.

### 4. Secrets Never in State
Database passwords come from AWS Secrets Manager at apply time using `data "aws_secretsmanager_secret_version"`. They are never stored in Terraform state.

### 5. Environment Parity
Dev, staging, and prod use the same modules. The only differences are the variable values in each environment's tfvars file (instance sizes, storage, deletion protection settings).
