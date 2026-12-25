locals {
  ec2_trust = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "ec2.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}
# Separate roles/profiles. Agent control channels do not need application secrets.
resource "aws_iam_role" "host" {
  for_each           = toset(["public", "private"])
  name               = "${var.name}-${each.key}-ec2-role"
  assume_role_policy = local.ec2_trust
}
resource "aws_iam_instance_profile" "host" {
  for_each = aws_iam_role.host
  name     = "${var.name}-${each.key}-ec2-profile"
  role     = each.value.name
}
resource "aws_iam_role_policy" "agent" {
  for_each = aws_iam_role.host
  name     = "session-manager-agent"
  role     = each.value.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["ssm:UpdateInstanceInformation", "ssm:ListInstanceAssociations", "ssm:ListAssociations", "ssm:DescribeAssociation", "ssm:GetDocument", "ssm:DescribeDocument", "ssm:UpdateAssociationStatus", "ssm:UpdateInstanceAssociationStatus", "ssm:PutInventory", "ssm:PutComplianceItems", "ssm:PutConfigurePackageResult"], Resource = "*" },
      { Effect = "Allow", Action = ["ssmmessages:CreateControlChannel", "ssmmessages:CreateDataChannel", "ssmmessages:OpenControlChannel", "ssmmessages:OpenDataChannel"], Resource = "*" },
      { Effect = "Allow", Action = ["ec2messages:AcknowledgeMessage", "ec2messages:DeleteMessage", "ec2messages:FailMessage", "ec2messages:GetEndpoint", "ec2messages:GetMessages", "ec2messages:SendReply"], Resource = "*" },
      { Effect = "Deny", Action = ["ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath"], Resource = "arn:aws:ssm:${var.region}:${var.account_id}:parameter/freshcart/*" }
    ]
  })
}
# Existing federated roles (recommended), or explicitly supplied users, assume
# this role. No IAM users, static access keys or application secret values exist here.
resource "aws_iam_role" "operator" {
  name                 = "${var.name}-operator"
  max_session_duration = 3600
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { AWS = sort(tolist(var.operator_principal_arns)) }, Action = "sts:AssumeRole" }]
  })
}
resource "aws_iam_role_policy" "operator" {
  role = aws_iam_role.operator.id
  name = "freshcart-operations"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["ec2:DescribeInstances", "ec2:DescribeVolumes", "ec2:DescribeSnapshots", "ec2:DescribeInstanceStatus", "ssm:DescribeInstanceInformation", "ssm:GetConnectionStatus", "ssm:GetCommandInvocation", "ssm:ListCommands", "ssm:ListCommandInvocations", "ce:GetCostAndUsage", "budgets:ViewBudget"], Resource = "*" },
      { Effect = "Allow", Action = ["ec2:StartInstances", "ec2:StopInstances", "ssm:StartSession", "ssm:SendCommand"], Resource = "arn:aws:ec2:${var.region}:${var.account_id}:instance/*", Condition = { StringEquals = { "aws:ResourceTag/Project" = "FreshCart", "aws:ResourceTag/Environment" = "demo" } } },
      { Effect = "Allow", Action = ["ssm:StartSession", "ssm:SendCommand"], Resource = ["arn:aws:ssm:${var.region}::document/AWS-StartPortForwardingSession", "arn:aws:ssm:${var.region}::document/AWS-RunShellScript", "arn:aws:ssm:${var.region}::document/SSM-SessionManagerRunShell", "arn:aws:ssm:${var.region}:${var.account_id}:document/SSM-SessionManagerRunShell"] },
      { Effect = "Allow", Action = ["ssm:ResumeSession", "ssm:TerminateSession"], Resource = "arn:aws:ssm:${var.region}:${var.account_id}:session/*" },
      { Effect = "Allow", Action = ["ssm:GetParameter", "ssm:GetParameters", "ssm:PutParameter"], Resource = "arn:aws:ssm:${var.region}:${var.account_id}:parameter/freshcart/demo/*" },
      { Effect = "Allow", Action = ["kms:Encrypt", "kms:Decrypt", "kms:GenerateDataKey"], Resource = "arn:aws:kms:${var.region}:${var.account_id}:key/*", Condition = { StringEquals = { "kms:ViaService" = "ssm.${var.region}.amazonaws.com" }, StringLike = { "kms:EncryptionContext:PARAMETER_ARN" = "arn:aws:ssm:${var.region}:${var.account_id}:parameter/freshcart/demo/*" } } },
      { Effect = "Allow", Action = "ec2:CreateSnapshot", Resource = "arn:aws:ec2:${var.region}:${var.account_id}:volume/*", Condition = { StringEquals = { "aws:ResourceTag/Project" = "FreshCart", "aws:ResourceTag/Environment" = "demo" } } },
      { Effect = "Allow", Action = "ec2:CreateSnapshot", Resource = "arn:aws:ec2:${var.region}::snapshot/*", Condition = { StringEquals = { "aws:RequestTag/Project" = "FreshCart", "aws:RequestTag/Protected" = "true" } } },
      { Effect = "Allow", Action = "ec2:CreateTags", Resource = "arn:aws:ec2:${var.region}::snapshot/*", Condition = { StringEquals = { "ec2:CreateAction" = "CreateSnapshot" } } }
    ]
  })
}
