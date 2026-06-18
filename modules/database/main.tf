# =============================================================
# Module: database
# Purpose: Creates RDS instance with subnet group, parameter
#          group, and security group. Passwords stored in
#          AWS Secrets Manager — never in Terraform state.
# =============================================================

# Fetch DB password from Secrets Manager (NEVER hardcode passwords)
data "aws_secretsmanager_secret_version" "db_password" {
  secret_id = "${var.project}/${var.environment}/db/master-password"
}

# DB Subnet Group
resource "aws_db_subnet_group" "main" {
  name        = "${var.project}-${var.environment}-db-subnet-group"
  subnet_ids  = var.private_subnet_ids
  description = "Subnet group for ${var.project} ${var.environment} RDS"

  tags = merge(var.common_tags, {
    Name = "${var.project}-${var.environment}-db-subnet-group"
  })
}

# DB Parameter Group
resource "aws_db_parameter_group" "main" {
  family = var.db_parameter_family
  name   = "${var.project}-${var.environment}-db-params"

  dynamic "parameter" {
    for_each = var.db_parameters
    content {
      name  = parameter.value.name
      value = parameter.value.value
    }
  }

  tags = merge(var.common_tags, {
    Name = "${var.project}-${var.environment}-db-params"
  })
}

# RDS Instance
resource "aws_db_instance" "main" {
  identifier        = "${var.project}-${var.environment}-${var.db_name}"
  engine            = var.engine
  engine_version    = var.engine_version
  instance_class    = var.instance_class
  allocated_storage = var.allocated_storage
  storage_type      = "gp3"
  storage_encrypted = true    # Always encrypt at rest

  db_name  = var.db_name
  username = var.db_username
  password = data.aws_secretsmanager_secret_version.db_password.secret_string

  db_subnet_group_name   = aws_db_subnet_group.main.name
  parameter_group_name   = aws_db_parameter_group.main.name
  vpc_security_group_ids = [var.security_group_id]

  # High Availability
  multi_az = var.environment == "prod" ? true : false

  # Backup
  backup_retention_period = var.environment == "prod" ? 30 : 7
  backup_window           = "03:00-04:00"
  maintenance_window      = "sun:04:00-sun:05:00"

  # Monitoring
  monitoring_interval = 60
  monitoring_role_arn = var.monitoring_role_arn

  # Protection
  deletion_protection       = var.environment == "prod" ? true : false
  skip_final_snapshot       = var.environment == "prod" ? false : true
  final_snapshot_identifier = var.environment == "prod" ? "${var.project}-${var.environment}-final" : null

  tags = merge(var.common_tags, {
    Name = "${var.project}-${var.environment}-${var.db_name}"
  })
}
