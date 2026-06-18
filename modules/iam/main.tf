# =============================================================
# Module: iam
# Purpose: Creates least-privilege IAM roles per stack.
#          Each stack gets its own role with only the
#          permissions it needs (Principle of Least Privilege).
# =============================================================

# Trust policy allowing Terraform Enterprise to assume this role
data "aws_iam_policy_document" "assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = var.trusted_services
    }
  }
}

resource "aws_iam_role" "stack_role" {
  name               = "${var.project}-${var.environment}-${var.stack_name}-role"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json
  description        = "Least-privilege role for ${var.stack_name} stack in ${var.environment}"

  tags = merge(var.common_tags, {
    Name  = "${var.project}-${var.environment}-${var.stack_name}-role"
    Stack = var.stack_name
  })
}

# Attach the inline policy scoped to what this stack needs
resource "aws_iam_role_policy" "stack_policy" {
  name   = "${var.project}-${var.environment}-${var.stack_name}-policy"
  role   = aws_iam_role.stack_role.id
  policy = var.policy_json
}

# Optional: attach managed policies (e.g., ReadOnlyAccess for monitoring)
resource "aws_iam_role_policy_attachment" "managed_policies" {
  for_each   = toset(var.managed_policy_arns)
  role       = aws_iam_role.stack_role.name
  policy_arn = each.value
}

# Instance profile for EC2 (only needed for compute stack)
resource "aws_iam_instance_profile" "app" {
  count = var.create_instance_profile ? 1 : 0
  name  = "${var.project}-${var.environment}-${var.stack_name}-instance-profile"
  role  = aws_iam_role.stack_role.name

  tags = var.common_tags
}
