# Inline rules intentionally match the original foundation addresses for migration.
resource "aws_security_group" "public" {
  name        = "${var.name}-public-sg"
  description = "Public web access and HTTP/HTTPS NAT forwarding"
  vpc_id      = var.vpc_id
  ingress {
    description = "HTTP including ACME and private NAT forwarding"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    description = "Public HTTPS and private HTTPS NAT forwarding"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    description = "HTTP packages, upstream and NAT traffic"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    description = "HTTPS SSM, ACME and NAT traffic"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "${var.name}-public-sg" }
}
resource "aws_security_group" "private" {
  name        = "${var.name}-private-sg"
  description = "Private K3s application access through public Nginx"
  vpc_id      = var.vpc_id
  ingress {
    description     = "Traefik private HTTP from edge reverse proxy"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.public.id]
  }
  egress {
    description = "HTTP through NAT"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    description = "HTTPS through NAT"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "${var.name}-private-sg" }
}
# VPC DNS and Amazon Time Sync are link-local AWS services. No public DNS/NTP
# egress is required. There is no inbound SSH, Kubernetes API or NodePort rule.
