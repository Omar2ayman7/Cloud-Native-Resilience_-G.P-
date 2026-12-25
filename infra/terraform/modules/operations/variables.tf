variable "name" { type = string }
variable "account_id" { type = string }
variable "region" { type = string }
variable "instance_ids" { type = map(string) }
variable "instance_arns" { type = map(string) }
variable "notification_emails" { type = set(string) }
variable "trial_start" { type = string }
variable "trial_end" { type = string }
