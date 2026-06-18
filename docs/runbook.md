# Deployment Runbook

## Deploying Infrastructure Changes

```bash
# 1. Always plan first and review carefully
cd stacks/infrastructure/prod
terraform init -reconfigure
terraform plan -out=tfplan

# 2. Review the plan — look for unexpected destroys!
terraform show tfplan

# 3. Apply only after approval
terraform apply tfplan
```

## Deploying a Database Change

```bash
cd stacks/database/prod
terraform init
terraform plan -out=tfplan

# IMPORTANT: Check for any destroy actions on the RDS instance
# If you see "aws_db_instance will be destroyed" — STOP and investigate
terraform show tfplan | grep -A5 "will be destroyed"

terraform apply tfplan
```

## Rolling Back

```bash
# Revert the code in git, then re-apply
git revert HEAD
terraform plan -out=rollback.tfplan
terraform apply rollback.tfplan
```

## Importing Existing Resources

```bash
# If a resource was created outside Terraform and needs to be managed
terraform import module.networking.aws_vpc.main vpc-0abc12345
```

## Drift Detection

```bash
# Detect manual changes made outside Terraform (drift)
terraform plan -refresh-only
```
