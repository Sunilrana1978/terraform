# =============================================================
# Locals — derived values used across the stack
# =============================================================
locals {
  common_tags = {
    Project     = var.project
    Environment = var.environment
    Stack       = "infrastructure"
    ManagedBy   = "terraform"
  }
}
