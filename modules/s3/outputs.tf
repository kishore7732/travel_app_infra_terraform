# modules/s3/outputs.tf
output "static_assets_bucket_name" {
  description = "Name of the static assets bucket"
  value       = var.create_static_assets_bucket ? aws_s3_bucket.static_assets[0].id : null
}

output "static_assets_bucket_arn" {
  description = "ARN of the static assets bucket"
  value       = var.create_static_assets_bucket ? aws_s3_bucket.static_assets[0].arn : null
}

output "static_assets_bucket_domain_name" {
  description = "Domain name of the static assets bucket"
  value       = var.create_static_assets_bucket ? aws_s3_bucket.static_assets[0].bucket_domain_name : null
}

output "backups_bucket_name" {
  description = "Name of the backups bucket"
  value       = var.create_backups_bucket ? aws_s3_bucket.backups[0].id : null
}

output "backups_bucket_arn" {
  description = "ARN of the backups bucket"
  value       = var.create_backups_bucket ? aws_s3_bucket.backups[0].arn : null
}

output "access_logs_bucket_name" {
  description = "Name of the access logs bucket"
  value       = var.create_access_logs_bucket ? aws_s3_bucket.access_logs[0].id : null
}

output "kms_key_id" {
  description = "KMS key ID for S3 encryption"
  value       = var.create_static_assets_bucket || var.create_backups_bucket ? aws_kms_key.s3[0].key_id : null
}

output "bucket_domain_name" {
  description = "Domain name of the static assets bucket (for CloudFront origin)"
  value       = var.create_static_assets_bucket ? aws_s3_bucket.static_assets[0].bucket_domain_name : null
}
      storage_class = "GLACIER"
    }

    # Delete old versions after 365 days
    noncurrent_version_expiration {
      noncurrent_days = 365
    }

    # Delete incomplete multipart uploads after 7 days
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

# Lifecycle policies for backups
resource "aws_s3_bucket_lifecycle_configuration" "backups" {
  count = var.create_backups_bucket ? 1 : 0

  bucket = aws_s3_bucket.backups[0].id

  rule {
    id     = "backups_lifecycle"
    status = "Enabled"

    # Transition to IA after 30 days
    transition {
      days          = 30
      storage_class = "STANDARD_IA"
    }

    # Transition to Glacier after 90 days
    transition {
      days          = 90