output "workspace_ids" {
  description = "Map of workspace key (stack-env) to TFE workspace ID"
  value = {
    for k, ws in tfe_workspace.stacks : k => ws.id
  }
}

output "workspace_urls" {
  description = "Map of workspace key to TFE UI URL"
  value = {
    for k, ws in tfe_workspace.stacks :
    k => "https://app.terraform.io/app/${var.tfe_organization}/workspaces/${ws.name}"
  }
}

output "variable_set_ids" {
  description = "Map of environment to variable set ID"
  value = {
    for env, vs in tfe_variable_set.aws_credentials : env => vs.id
  }
}
