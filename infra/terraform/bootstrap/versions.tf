terraform {
  required_version = ">= 1.11, < 2.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 6.50.0"
    }
  }

  backend "s3" {
    bucket       = "freshcart-tfstate-504736348046-omar7-gp"
    key          = "freshcart/bootstrap/terraform.tfstate"
    region       = "eu-central-1"
    profile      = "freshcart"
    encrypt      = true
    use_lockfile = true
  }
}
