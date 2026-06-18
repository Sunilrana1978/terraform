# =============================================================
# TFE Workspace Design
#
# Workspace naming convention: {project}-{stack}-{environment}
# Example: myapp-infrastructure-prod
#
# Stack × Environment matrix → 9 workspaces total:
#   infrastructure: dev, staging, prod
#   database:       dev, staging, prod
#   application:    dev, staging, prod
#
# Execution model:
#   - dev/staging: auto-apply after plan succeeds
#   - prod:        manual approval required before apply
#   - All workspaces: VCS-driven, trigger only on relevant paths
# =============================================================

locals {
  stacks = ["infrastructure", "database", "application"]
  envs   = ["dev", "staging", "prod"]

  workspace_matrix = {
    for pair in setproduct(local.stacks, local.envs) :
    "${pair[0]}-${pair[1]}" => {
      stack       = pair[0]
      environment = pair[1]
      auto_apply  = pair[1] != "prod"
    }
  }
}

# =============================================================
# Workspaces
# =============================================================
resource "tfe_workspace" "stacks" {
  for_each = local.workspace_matrix

  name              = "${var.project}-${each.key}"
  organization      = var.tfe_organization
  terraform_version = var.terraform_version
  execution_mode    = "remote"
  auto_apply        = each.value.auto_apply

  # VCS integration — a push to `main` triggers a speculative plan;
  # merging triggers the full plan + apply cycle.
  vcs_repo {
    identifier     = "${var.github_org}/${var.github_repo}"
    branch         = "main"
    oauth_token_id = var.vcs_oauth_token_id
  }

  working_directory = "stacks/${each.value.stack}/${each.value.environment}"

  # Scope run triggers to files that actually affect this workspace.
  trigger_prefixes = [
    "stacks/${each.value.stack}/${each.value.environment}",
    "modules/${each.value.stack}",
  ]

  tag_names = [each.value.stack, each.value.environment, "managed-by-terraform"]
}

# =============================================================
# Variable Sets — AWS credentials, one per environment
#
# Each environment maps to a separate AWS account.
# Variable sets are scoped to workspaces (not org-wide) to
# prevent dev credentials leaking into prod workspaces.
# =============================================================
resource "tfe_variable_set" "aws_credentials" {
  for_each = toset(local.envs)

  name         = "aws-credentials-${each.key}"
  description  = "AWS environment credentials for ${each.key} (account ${var.aws_account_ids[each.key]})"
  organization = var.tfe_organization
  global       = false
}

resource "tfe_variable" "aws_account_id" {
  for_each = toset(local.envs)

  key             = "AWS_ACCOUNT_ID"
  value           = var.aws_account_ids[each.key]
  category        = "env"
  sensitive       = true
  variable_set_id = tfe_variable_set.aws_credentials[each.key].id
}

resource "tfe_variable" "aws_region" {
  for_each = toset(local.envs)

  key             = "AWS_DEFAULT_REGION"
  value           = "us-west-2"
  category        = "env"
  variable_set_id = tfe_variable_set.aws_credentials[each.key].id
}

# Bind each variable set to the workspaces in its environment.
resource "tfe_workspace_variable_set" "aws_credentials" {
  for_each = local.workspace_matrix

  variable_set_id = tfe_variable_set.aws_credentials[each.value.environment].id
  workspace_id    = tfe_workspace.stacks[each.key].id
}

# =============================================================
# Team Access (RBAC)
#
# Platform team → admin on infrastructure + database,
#                 write on application (can deploy but not destroy infra)
# App team      → write on application stacks only,
#                 read on infra/database (can view outputs, no changes)
# =============================================================
data "tfe_team" "platform" {
  name         = "platform-team"
  organization = var.tfe_organization
}

data "tfe_team" "app" {
  name         = "app-team"
  organization = var.tfe_organization
}

resource "tfe_team_access" "platform_admin_infra_db" {
  for_each = {
    for k, v in local.workspace_matrix : k => v
    if v.stack != "application"
  }

  access       = "admin"
  team_id      = data.tfe_team.platform.id
  workspace_id = tfe_workspace.stacks[each.key].id
}

resource "tfe_team_access" "platform_write_app" {
  for_each = {
    for k, v in local.workspace_matrix : k => v
    if v.stack == "application"
  }

  access       = "write"
  team_id      = data.tfe_team.platform.id
  workspace_id = tfe_workspace.stacks[each.key].id
}

resource "tfe_team_access" "app_team_write_app" {
  for_each = {
    for k, v in local.workspace_matrix : k => v
    if v.stack == "application"
  }

  access       = "write"
  team_id      = data.tfe_team.app.id
  workspace_id = tfe_workspace.stacks[each.key].id
}

resource "tfe_team_access" "app_team_read_infra_db" {
  for_each = {
    for k, v in local.workspace_matrix : k => v
    if v.stack != "application"
  }

  access       = "read"
  team_id      = data.tfe_team.app.id
  workspace_id = tfe_workspace.stacks[each.key].id
}

# =============================================================
# Run Notifications
# Post Slack alerts on failed runs and required approvals.
# =============================================================
resource "tfe_notification_configuration" "slack" {
  for_each = var.slack_webhook_url != "" ? local.workspace_matrix : {}

  name             = "slack-${each.key}"
  enabled          = true
  destination_type = "slack"
  url              = var.slack_webhook_url
  workspace_id     = tfe_workspace.stacks[each.key].id

  triggers = [
    "run:errored",
    "run:needs_attention",  # awaiting manual approval
  ]
}
