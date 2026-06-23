# Terraform Workspaces vs Separate Directories

This document explains why this project uses separate directories per environment rather than Terraform workspaces, and when each approach is appropriate.

## How each approach works

**Separate directories** (current approach) — each `stacks/<stack>/<env>/` is an independent root module with its own backend configuration, variable defaults, and state file. Changing environments means changing directory.

**Terraform Workspaces** — a single directory holds all `.tf` code. Multiple state files are switched at runtime via `terraform workspace select <env>`. Environment differences are handled via `terraform.workspace` conditionals or per-environment `.tfvars` files.

---

## Comparison

| | Separate directories | Terraform Workspaces |
|---|---|---|
| Environment config | Explicit defaults per `variables.tf` | Conditionals on `terraform.workspace` or per-env `.tfvars` |
| Blast radius | Physically isolated — wrong `cd` is recoverable | Single `apply` in wrong workspace hits wrong environment silently |
| State isolation | Separate S3 keys by design | Separate S3 keys, but switched by a runtime flag |
| Code duplication | Higher — one directory per stack/env combination | Lower — one directory per stack |
| Drift between envs | Possible — files can diverge silently | Impossible — all envs share identical code |
| CI/CD | Explicit path per env in each workflow job | Must pass `-var-file` or select workspace before every apply |
| `terraform init` | Required per directory | Once, then `terraform workspace select` |

---

## Why this project uses separate directories

### 1. Safety at the prod boundary

`database/prod` runs `db.r6g.large` with 500 GB storage and deletion protection enabled. `database/dev` runs `db.t3.medium` with 20 GB. These are not just different variable values — they represent a fundamentally different risk profile. Keeping them in separate directories means:

- A `cd stacks/database/dev && terraform apply` cannot accidentally touch prod
- A `terraform workspace select prod` mistake in CI or locally is silent and potentially catastrophic

### 2. Stacks have different code, not just different values

The three stacks (`infrastructure`, `database`, `application`) each have distinct resources and module calls. Workspaces address the environment dimension only — you would still need separate directories per stack. The problem workspaces solve (collapsing dev/staging/prod into one directory) does not eliminate the need for separate directories in this architecture.

### 3. Intentional, auditable divergence

The Terraform documentation states:

> "Workspaces are not suitable for system decomposition or deployment of distinct configurations — use separate directories for that."

Environment directories are allowed to diverge from each other intentionally. For example, `infrastructure/prod` uses 3 AZs while `infrastructure/dev` uses 2. This is a deliberate cost-saving decision that is explicit in `variables.tf` and visible in code review — not a runtime conditional buried in `main.tf`.

### 4. CI/CD clarity

`terraform-apply.yml` references `stacks/application/dev` and `stacks/application/prod` as explicit paths. There is no workspace selection step that could be skipped, misconfigured, or forgotten.

---

## When Terraform Workspaces are appropriate

- Small, single-stack projects where infrastructure is truly identical across environments and only variable values differ
- Teams with strict CI/CD controls that prevent manual `terraform apply` runs where workspace selection could be forgotten
- Projects where reducing code duplication is a higher priority than physical environment isolation

---

## Reducing duplication without workspaces

The main cost of the separate-directory approach is repetition — 9 `main.tf` files that are structurally similar with only a few values changing per environment. If this becomes a maintenance burden as the project grows, the recommended path is **Terragrunt**:

- A root `terragrunt.hcl` generates the repetitive `backend` and `provider` blocks
- Each `stacks/<stack>/<env>/terragrunt.hcl` supplies only the environment-specific values
- The actual resource code lives once in `modules/`
- State remains fully isolated per environment (same S3 key pattern as today)

This gives the duplication benefits of workspaces with the isolation benefits of separate directories.

---

## State key layout (current)

All environments share one S3 bucket but use separate keys — the same isolation guarantee as workspaces, without the runtime switching risk:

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
