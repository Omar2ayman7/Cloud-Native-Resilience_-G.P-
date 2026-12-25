output "instance_ids" { value = { edge = aws_instance.edge.id, node = aws_instance.node.id } }
output "instance_arns" { value = { edge = aws_instance.edge.arn, node = aws_instance.node.arn } }
output "edge_ip" { value = aws_eip.edge.public_ip }
output "data_volume_id" { value = aws_ebs_volume.data.id }
output "edge_eni_id" { value = aws_network_interface.edge.id }
output "node_eni_id" { value = aws_network_interface.node.id }
