# Page 1 / Detail 01: one AZ, separate public and private subnets.
resource "aws_vpc" "freshcart" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "${var.name}-vpc" }
}
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.freshcart.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = false
  tags                    = { Name = "${var.name}-public-subnet" }
}
resource "aws_subnet" "private" {
  vpc_id                  = aws_vpc.freshcart.id
  cidr_block              = "10.0.2.0/24"
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = false
  tags                    = { Name = "${var.name}-private-subnet" }
}
resource "aws_internet_gateway" "public" {
  vpc_id = aws_vpc.freshcart.id
  tags   = { Name = "${var.name}-igw" }
}
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.freshcart.id
  tags   = { Name = "${var.name}-public-rt" }
}
resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.public.id
}
resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.freshcart.id
  tags   = { Name = "${var.name}-private-rt" }
}
resource "aws_route_table_association" "private" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private.id
}
# The default VPC network ACL already permits ingress and egress, as drawn.
# Compute supplies the NAT ENI and owns the private default route.
