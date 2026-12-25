moved {
  from = aws_vpc.freshcart
  to   = module.network.aws_vpc.freshcart
}
moved {
  from = aws_subnet.public
  to   = module.network.aws_subnet.public
}
moved {
  from = aws_subnet.private
  to   = module.network.aws_subnet.private
}
moved {
  from = aws_internet_gateway.public
  to   = module.network.aws_internet_gateway.public
}
moved {
  from = aws_route.public_internet
  to   = module.network.aws_route.public_internet
}
moved {
  from = aws_route_table.public
  to   = module.network.aws_route_table.public
}
moved {
  from = aws_route_table.private
  to   = module.network.aws_route_table.private
}
moved {
  from = aws_route_table_association.public
  to   = module.network.aws_route_table_association.public
}
moved {
  from = aws_route_table_association.private
  to   = module.network.aws_route_table_association.private
}
moved {
  from = aws_security_group.public
  to   = module.security.aws_security_group.public
}
moved {
  from = aws_security_group.private
  to   = module.security.aws_security_group.private
}
moved {
  from = aws_iam_role.public_ec2
  to   = module.identity.aws_iam_role.host["public"]
}
moved {
  from = aws_iam_role.private_ec2
  to   = module.identity.aws_iam_role.host["private"]
}
moved {
  from = aws_iam_instance_profile.public_ec2
  to   = module.identity.aws_iam_instance_profile.host["public"]
}
moved {
  from = aws_iam_instance_profile.private_ec2
  to   = module.identity.aws_iam_instance_profile.host["private"]
}
