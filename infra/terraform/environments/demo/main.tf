data "aws_ami" "ubuntu" {
  owners = ["099720109477"]
  filter {
    name   = "image-id"
    values = [var.ubuntu_ami_id]
  }
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
  filter {
    name   = "state"
    values = ["available"]
  }
}
module "network" {
  source            = "../../modules/network"
  name              = "freshcart"
  availability_zone = "eu-central-1a"
}
module "security" {
  source = "../../modules/security"
  name   = "freshcart"
  vpc_id = module.network.vpc_id
}
module "identity" {
  source                  = "../../modules/identity"
  name                    = "freshcart"
  account_id              = var.aws_account_id
  region                  = "eu-central-1"
  operator_principal_arns = var.operator_principal_arns
}
module "compute" {
  source                 = "../../modules/compute"
  name                   = "freshcart"
  availability_zone      = "eu-central-1a"
  ami_id                 = data.aws_ami.ubuntu.id
  public_subnet_id       = module.network.public_subnet_id
  private_subnet_id      = module.network.private_subnet_id
  private_route_table_id = module.network.private_route_table_id
  edge_sg_id             = module.security.edge_sg_id
  node_sg_id             = module.security.node_sg_id
  edge_profile           = module.identity.edge_profile
  node_profile           = module.identity.node_profile
  domain_name            = var.domain_name
  snapshot_id            = var.restore_snapshot_id
  depends_on             = [module.network, module.identity]
}
module "operations" {
  source              = "../../modules/operations"
  name                = "freshcart"
  account_id          = var.aws_account_id
  region              = "eu-central-1"
  instance_ids        = module.compute.instance_ids
  instance_arns       = module.compute.instance_arns
  notification_emails = var.notification_emails
  trial_start         = var.trial_start
  trial_end           = var.trial_end
}

# Fail a real plan if the trial has already expired. This is local Terraform state,
# not an AWS service, and does not automatically start or stop anything.
resource "terraform_data" "trial_guard" {
  input = var.trial_end
  lifecycle {
    precondition {
      condition     = timecmp(var.trial_end, plantimestamp()) > 0
      error_message = "Trial end is in the past. Review budget/credit eligibility before changing the trial window."
    }
    precondition {
      condition     = startswith(var.deployment_role_arn, "arn:aws:iam::${var.aws_account_id}:role/")
      error_message = "The deployment role must belong to the selected AWS account."
    }
  }
}
