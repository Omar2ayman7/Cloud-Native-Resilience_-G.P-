output "edge_profile" { value = aws_iam_instance_profile.host["public"].name }
output "node_profile" { value = aws_iam_instance_profile.host["private"].name }
output "operator_role_arn" { value = aws_iam_role.operator.arn }
