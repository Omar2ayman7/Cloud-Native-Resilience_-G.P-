variable "aws_account_id" { type = string }
variable "state_bucket_name" {
  type        = string
  description = "Globally unique lowercase bucket name, for example freshcart-tfstate-ACCOUNT_ID."
  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.state_bucket_name))
    error_message = "Use 3-63 lowercase letters/digits/hyphens."
  }
}
