# Sentinel Policies

Sentinel runs automatically in Terraform Enterprise BEFORE `terraform apply`.
Policies enforce governance rules that cannot be bypassed.

## Active Policies

| Policy                              | Enforcement | Description                                 |
|-------------------------------------|-------------|---------------------------------------------|
| restrict-public-s3                  | Hard Mandatory | Block all public S3 buckets              |
| restrict-db-deletion-protection     | Hard Mandatory | Prod RDS must have deletion protection   |
| restrict-instance-types             | Soft Mandatory | Only approved instance types allowed     |

### Enforcement Levels
- **Hard Mandatory** — Cannot be overridden. Apply is blocked.
- **Soft Mandatory** — Can be overridden by a privileged user with justification.
- **Advisory** — Informational warning only.

## Adding a New Policy

1. Write the `.sentinel` file in `policies/sentinel/`
2. Add it to the policy set in Terraform Enterprise UI or `sentinel.hcl`
3. Test it using `sentinel test` CLI before committing
