variable "project"           { type = string; default = "myapp" }
variable "environment"       { type = string; default = "dev" }
variable "aws_region"        { type = string; default = "us-west-2" }
variable "db_name"           { type = string; default = "appdb" }
variable "db_username"       { type = string; default = "dbadmin" }
variable "db_instance_class" { type = string; default = "db.t3.medium" }
variable "allocated_storage" { type = number; default = 20 }
