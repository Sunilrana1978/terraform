output "role_arn"              { value = aws_iam_role.stack_role.arn }
output "role_name"             { value = aws_iam_role.stack_role.name }
output "instance_profile_arn"  { 
  value = var.create_instance_profile ? aws_iam_instance_profile.app[0].arn : null 
}
