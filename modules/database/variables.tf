variable "project"           { type = string }
variable "environment"       { type = string }
variable "db_name"           { type = string }
variable "db_username"       { type = string }
variable "engine"            { type = string; default = "postgres" }
variable "engine_version"    { type = string; default = "15.4" }
variable "instance_class"    { type = string; default = "db.t3.medium" }
variable "allocated_storage" { type = number; default = 100 }
variable "db_parameter_family" { type = string; default = "postgres15" }
variable "private_subnet_ids" { type = list(string) }
variable "security_group_id"  { type = string }
variable "monitoring_role_arn" { type = string }
variable "db_parameters" {
  type = list(object({ name = string, value = string }))
  default = []
}
variable "common_tags" { type = map(string); default = {} }
