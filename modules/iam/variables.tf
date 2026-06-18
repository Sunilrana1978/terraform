variable "project"                 { type = string }
variable "environment"             { type = string }
variable "stack_name"              { type = string }
variable "trusted_services"        { type = list(string); default = ["ec2.amazonaws.com"] }
variable "policy_json"             { type = string }
variable "managed_policy_arns"     { type = list(string); default = [] }
variable "create_instance_profile" { type = bool; default = false }
variable "common_tags"             { type = map(string); default = {} }
