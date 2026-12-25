output "edge_public_ip" { value = module.compute.edge_ip }
output "instance_ids" { value = module.compute.instance_ids }
output "data_volume_id" { value = module.compute.data_volume_id }
output "operator_role_arn" { value = module.identity.operator_role_arn }
output "domain_name" { value = var.domain_name }
output "certbot_email" { value = var.certbot_email }
output "recovery_identity" { value = { node_hostname = "freshcart-node", node_ip = "10.0.2.10", edge_eni = module.compute.edge_eni_id, node_eni = module.compute.node_eni_id } }
output "sns_topic_arn" { value = module.operations.topic_arn }
