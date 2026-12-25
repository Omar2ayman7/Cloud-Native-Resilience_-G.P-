output "edge_sg_id" { value = aws_security_group.public.id }
output "node_sg_id" { value = aws_security_group.private.id }
