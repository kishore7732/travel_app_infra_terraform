# modules/s3/variables.tf
variable "name_prefix" {
  description = "Name prefix for resources"
  type        = string
}

variable "create_static_assets_bucket" {
  description = "Create S3 bucket for static assets"
  type        = bool
  default     = true
}

variable "create_backups_bucket" {
  description = "Create S3 bucket for backups"
  type        = bool
  default     = true
}

variable "create_access_logs_bucket" {
  description = "Create S3 bucket for access logs"
  type        = bool
  default     = false
}

variable "domain_name" {
  description = "Domain name for CORS configuration"
  type        = string
  default     = ""
}

variable "cloudfront_oai_iam_arn" {
  description = "CloudFront Origin Access Identity IAM ARN"
  type        = string
  default     = null
}

variable "backup_notification_topic_arn" {
  description = "SNS topic ARN for backup notifications"
  type        = string
  default     = null
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "tags" {
  description = "A map of tags to assign to the resources"
  type        = map(string)
  default     = {}
}
