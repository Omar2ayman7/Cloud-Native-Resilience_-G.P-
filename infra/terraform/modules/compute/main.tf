# Independent interfaces preserve node identity and the NAT route on replacement.
resource "aws_network_interface" "edge" {
  subnet_id         = var.public_subnet_id
  private_ips       = ["10.0.1.10"]
  security_groups   = [var.edge_sg_id]
  source_dest_check = false
  tags              = { Name = "${var.name}-edge-eni" }
  lifecycle { prevent_destroy = true }
}
resource "aws_network_interface" "node" {
  subnet_id       = var.private_subnet_id
  private_ips     = ["10.0.2.10"]
  security_groups = [var.node_sg_id]
  tags            = { Name = "${var.name}-node-eni" }
  lifecycle { prevent_destroy = true }
}
resource "aws_eip" "edge" {
  domain                    = "vpc"
  network_interface         = aws_network_interface.edge.id
  associate_with_private_ip = "10.0.1.10"
  tags                      = { Name = "${var.name}-edge-eip" }
  lifecycle { prevent_destroy = true }
}
resource "aws_route" "private_internet" {
  route_table_id         = var.private_route_table_id
  destination_cidr_block = "0.0.0.0/0"
  network_interface_id   = aws_network_interface.edge.id
}
resource "aws_ebs_volume" "data" {
  availability_zone = var.availability_zone
  type              = "gp3"
  size              = 12
  encrypted         = true
  snapshot_id       = var.snapshot_id
  tags              = { Name = "${var.name}-k3s-data", Protected = "true" }
  lifecycle { prevent_destroy = true }
}
resource "aws_instance" "edge" {
  ami                  = var.ami_id
  instance_type        = "t3.micro"
  iam_instance_profile = var.edge_profile
  primary_network_interface {
    network_interface_id = aws_network_interface.edge.id
  }
  credit_specification { cpu_credits = "standard" }
  root_block_device {
    volume_type           = "gp3"
    volume_size           = 8
    encrypted             = true
    delete_on_termination = true
  }
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }
  user_data                   = templatefile("${path.module}/templates/edge.sh.tftpl", { domain = var.domain_name })
  user_data_replace_on_change = true
  tags                        = { Name = "${var.name}-edge", Role = "edge" }
  volume_tags                 = { Project = "FreshCart", Environment = "demo", Name = "${var.name}-edge-root" }
  depends_on                  = [aws_eip.edge]
  lifecycle {
    ignore_changes = [source_dest_check]
  }
}
resource "aws_instance" "node" {
  ami                  = var.ami_id
  instance_type        = "m7i-flex.large"
  iam_instance_profile = var.node_profile
  primary_network_interface {
    network_interface_id = aws_network_interface.node.id
  }
  root_block_device {
    volume_type           = "gp3"
    volume_size           = 24
    encrypted             = true
    delete_on_termination = true
  }
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }
  # Only OS preparation here. Data attachment and edge NAT must be ready before
  # the explicit SSM bootstrap installs K3s. This avoids a cloud-init race.
  user_data                   = file("${path.module}/templates/node.sh")
  user_data_replace_on_change = true
  tags                        = { Name = "${var.name}-node", Role = "node" }
  volume_tags                 = { Project = "FreshCart", Environment = "demo", Name = "${var.name}-node-root" }
  depends_on                  = [aws_instance.edge, aws_route.private_internet]
}
resource "aws_volume_attachment" "data" {
  device_name                    = "/dev/sdf"
  volume_id                      = aws_ebs_volume.data.id
  instance_id                    = aws_instance.node.id
  force_detach                   = false
  stop_instance_before_detaching = true
}
