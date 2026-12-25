variable "aws_account_id" {
  type        = string
  description = "Required AWS account ID; no credentials."
  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Provide a 12-digit AWS account ID."
  }
}
variable "deployment_role_arn" {
  type        = string
  description = "Existing deployment role assumed from short-lived AWS SSO/federated credentials."
  validation {
    condition     = can(regex("^arn:aws:iam::[0-9]{12}:role/.+$", var.deployment_role_arn))
    error_message = "Use an existing IAM role ARN, not a user/access key."
  }
}
variable "operator_principal_arns" {
  type        = set(string)
  description = "Existing Yasser/Khaled federated IAM role ARNs authorized to assume the scoped operator role."
  validation {
    condition     = length(var.operator_principal_arns) > 0 && alltrue([for a in var.operator_principal_arns : can(regex("^arn:aws:iam::[0-9]{12}:(role|user)/.+$", a))])
    error_message = "Supply at least one explicitly trusted role/user ARN; prefer federated roles."
  }
}
variable "notification_emails" {
  type        = set(string)
  description = "1-10 real email addresses for budget and SNS notifications; confirm SNS subscriptions."
  validation {
    condition     = length(var.notification_emails) >= 1 && length(var.notification_emails) <= 10 && alltrue([for e in var.notification_emails : can(regex("^[^ @]+@[^ @]+\\.[^ @]+$", e))])
    error_message = "Provide 1-10 valid notification email addresses."
  }
}
variable "certbot_email" {
  type        = string
  description = "Email used by the operator's Certbot enrollment command, not embedded in user data."
  validation {
    condition     = can(regex("^[^ @]+@[^ @]+\\.[^ @]+$", var.certbot_email))
    error_message = "Provide a valid Certbot contact email."
  }
}
variable "trial_start" {
  type        = string
  description = "Trial start in UTC RFC3339, for example 2027-01-01T00:00:00Z. Required."
  validation {
    condition     = can(formatdate("YYYY-MM-DD", var.trial_start)) && endswith(var.trial_start, "Z")
    error_message = "Use a valid UTC RFC3339 timestamp ending in Z."
  }
}
variable "trial_end" {
  type        = string
  description = "UTC stop-schedule expiry, after the final Cairo 21:10 stop, at most 31 days from start."
  validation {
    condition     = try(timecmp(var.trial_end, var.trial_start) > 0 && timecmp(var.trial_end, timeadd(var.trial_start, "744h")) <= 0 && endswith(var.trial_end, "Z"), false)
    error_message = "End must be UTC RFC3339, after start and within 31 days."
  }
}
variable "ubuntu_ami_id" {
  type        = string
  description = "Pinned Canonical Ubuntu 24.04 amd64 EBS AMI in eu-central-1; use the documented lookup before planning."
  validation {
    condition     = can(regex("^ami-[0-9a-f]{8,17}$", var.ubuntu_ami_id))
    error_message = "Select a real pinned Ubuntu 24.04 AMI ID."
  }
}
variable "domain_name" {
  type    = string
  default = "freshcart-store.duckdns.org"
  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$", var.domain_name)) && length(split(".", var.domain_name)) >= 2
    error_message = "Use a lowercase DNS hostname, without scheme, slash or shell characters."
  }
}
variable "restore_snapshot_id" {
  type        = string
  default     = null
  description = "Only for an explicitly planned recovery from a protected, quiesced data-volume snapshot."
}
