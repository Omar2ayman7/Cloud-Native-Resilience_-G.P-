
provider "aws" {
  region              = "eu-north-1"
  profile             = "freshcart"
  allowed_account_ids = [var.aws_account_id]

  default_tags {
    tags = {
      Project     = "FreshCart"
      Environment = "demo"
      ManagedBy   = "Terraform"
    }
  }
}
