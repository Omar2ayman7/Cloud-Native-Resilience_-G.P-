variable "name" { type = string }
variable "availability_zone" { type = string }
variable "ami_id" { type = string }
variable "public_subnet_id" { type = string }
variable "private_subnet_id" { type = string }
variable "private_route_table_id" { type = string }
variable "edge_sg_id" { type = string }
variable "node_sg_id" { type = string }
variable "edge_profile" { type = string }
variable "node_profile" { type = string }
variable "domain_name" { type = string }
variable "snapshot_id" {
  type        = string
  default     = null
  description = "Optional quiesced encrypted snapshot for disaster recovery; same-region, same node identity."
}
