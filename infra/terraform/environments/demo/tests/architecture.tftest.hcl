# All tests use a mocked provider. They never contact AWS or apply real resources.
mock_provider "aws" {
  mock_data "aws_ami" { defaults = { id = "ami-0123456789abcdef0" } }
  mock_resource "aws_iam_role" { defaults = { arn = "arn:aws:iam::123456789012:role/freshcart-test" } }
  mock_resource "aws_scheduler_schedule_group" { defaults = { arn = "arn:aws:scheduler:eu-central-1:123456789012:schedule-group/freshcart-trial" } }
  mock_resource "aws_sns_topic" { defaults = { arn = "arn:aws:sns:eu-central-1:123456789012:freshcart-operations" } }
  mock_resource "aws_instance" { defaults = { id = "i-0123456789abcdef0", arn = "arn:aws:ec2:eu-central-1:123456789012:instance/i-0123456789abcdef0" } }
}
variables {
  aws_account_id          = "123456789012"
  deployment_role_arn     = "arn:aws:iam::123456789012:role/test-deployer"
  operator_principal_arns = ["arn:aws:iam::123456789012:role/test-operator"]
  notification_emails     = ["operator@example.com"]
  certbot_email           = "operator@example.com"
  trial_start             = "2099-01-01T00:00:00Z"
  trial_end               = "2099-01-31T23:59:59Z"
  ubuntu_ami_id           = "ami-0123456789abcdef0"
}
run "integrated_plan" {
  command = plan
  assert {
    condition     = output.domain_name == "freshcart-store.duckdns.org"
    error_message = "The agreed public domain changed."
  }
  assert {
    condition     = output.recovery_identity.node_ip == "10.0.2.10" && output.recovery_identity.node_hostname == "freshcart-node"
    error_message = "Recovery must preserve node identity."
  }
}
run "reject_overlong_trial" {
  command = plan
  variables { trial_end = "2099-03-01T00:00:00Z" }
  expect_failures = [var.trial_end]
}
run "network_contract" {
  command = plan
  module { source = "../../modules/network" }
  variables {
    name              = "freshcart"
    availability_zone = "eu-central-1a"
  }
  assert {
    condition     = aws_vpc.freshcart.cidr_block == "10.0.0.0/16" && aws_subnet.public.cidr_block == "10.0.1.0/24" && aws_subnet.private.cidr_block == "10.0.2.0/24"
    error_message = "Final architecture CIDRs changed."
  }
  assert {
    condition     = !aws_subnet.private.map_public_ip_on_launch && !aws_subnet.public.map_public_ip_on_launch
    error_message = "Only the explicitly attached edge EIP may be public."
  }
}
run "security_contract" {
  command = plan
  module { source = "../../modules/security" }
  variables {
    name   = "freshcart"
    vpc_id = "vpc-0123456789abcdef0"
  }
  assert {
    condition     = alltrue([for rule in aws_security_group.private.ingress : rule.from_port == 80 && rule.to_port == 80 && try(length(rule.cidr_blocks), 0) == 0 && try(length(rule.security_groups), 0) == 1])
    error_message = "Private ingress must be port 80 from the edge security group, never public SSH/API/NodePort."
  }
  assert {
    condition     = alltrue([for rule in aws_security_group.public.ingress : contains([80, 443], rule.from_port)])
    error_message = "Public ingress must only expose HTTP and HTTPS."
  }
}
run "compute_contract" {
  command = plan
  module { source = "../../modules/compute" }
  variables {
    name                   = "freshcart"
    availability_zone      = "eu-central-1a"
    ami_id                 = "ami-0123456789abcdef0"
    public_subnet_id       = "subnet-0123456789abcdef0"
    private_subnet_id      = "subnet-0123456789abcdef1"
    private_route_table_id = "rtb-0123456789abcdef0"
    edge_sg_id             = "sg-0123456789abcdef0"
    node_sg_id             = "sg-0123456789abcdef1"
    edge_profile           = "freshcart-public-ec2-profile"
    node_profile           = "freshcart-private-ec2-profile"
    domain_name            = "freshcart-store.duckdns.org"
  }
  assert {
    condition     = aws_instance.edge.instance_type == "t3.micro" && aws_instance.node.instance_type == "m7i-flex.large" && one(aws_instance.edge.credit_specification).cpu_credits == "standard"
    error_message = "The fixed compute sizes or Standard CPU-credit choice changed."
  }
  assert {
    condition     = aws_ebs_volume.data.size == 12 && aws_ebs_volume.data.encrypted && one(aws_instance.edge.root_block_device).volume_size == 8 && one(aws_instance.node.root_block_device).volume_size == 24
    error_message = "Disk layout differs from the final design."
  }
  assert {
    condition     = !aws_network_interface.edge.source_dest_check && !aws_instance.edge.source_dest_check && one(aws_instance.node.metadata_options).http_tokens == "required"
    error_message = "NAT forwarding or IMDSv2 protection is missing."
  }
}
run "operations_contract" {
  command = plan
  module { source = "../../modules/operations" }
  variables {
    name                = "freshcart"
    account_id          = "123456789012"
    region              = "eu-central-1"
    instance_ids        = { edge = "i-0123456789abcdef0", node = "i-0123456789abcdef1" }
    instance_arns       = { edge = "arn:aws:ec2:eu-central-1:123456789012:instance/i-0123456789abcdef0", node = "arn:aws:ec2:eu-central-1:123456789012:instance/i-0123456789abcdef1" }
    notification_emails = ["operator@example.com"]
    trial_start         = "2099-01-01T00:00:00Z"
    trial_end           = "2099-01-31T23:59:59Z"
  }
  assert {
    condition     = aws_scheduler_schedule.stop["node"].schedule_expression == "cron(0 21 * * ? *)" && aws_scheduler_schedule.stop["edge"].schedule_expression == "cron(10 21 * * ? *)" && aws_scheduler_schedule.stop["node"].schedule_expression_timezone == "Africa/Cairo"
    error_message = "Shutdown order/timezone differs from the approved design."
  }
  assert {
    condition     = aws_budgets_budget.trial.limit_amount == "80" && !one(aws_budgets_budget.trial.cost_types).include_credit && length(aws_budgets_budget.trial.notification) == 3
    error_message = "Gross account-wide budget or the three thresholds changed."
  }
  assert {
    condition     = alltrue([for alarm in aws_cloudwatch_metric_alarm.host : alarm.treat_missing_data == "notBreaching"])
    error_message = "Planned nightly stops must not trigger missing-data host alarms."
  }
}

run "identity_contract" {
  command = plan
  module { source = "../../modules/identity" }
  variables {
    name                    = "freshcart"
    account_id              = "123456789012"
    region                  = "eu-central-1"
    operator_principal_arns = ["arn:aws:iam::123456789012:role/test-operator"]
  }
  assert {
    condition     = length(aws_iam_role.host) == 2 && aws_iam_instance_profile.host["public"].name != aws_iam_instance_profile.host["private"].name
    error_message = "Public/private hosts must use separate instance profiles."
  }
  assert {
    condition     = alltrue([for policy in aws_iam_role_policy.agent : anytrue([for statement in jsondecode(policy.policy).Statement : statement.Effect == "Deny" && contains(statement.Action, "ssm:GetParametersByPath")])])
    error_message = "Every instance profile must explicitly deny application parameter reads."
  }
}
