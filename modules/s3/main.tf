# modules/s3/main.tf

# Static Assets Bucket
resource "aws_s3_bucket" "static_assets" {
  count = var.create_static_assets_bucket ? 1 : 0

  bucket        = "${var.name_prefix}-static-assets-${random_id.static_suffix[0].hex}"
  force_destroy = var.environment != "prod"

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-static-assets"
    Type = "StaticAssets"
  })
}

resource "random_id" "static_suffix" {
  count = var.create_static_assets_bucket ? 1 : 0
  byte_length = 4
}

resource "aws_s3_bucket_versioning" "static_assets" {
  count = var.create_static_assets_bucket ? 1 : 0

  bucket = aws_s3_bucket.static_assets[0].id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_encryption" "static_assets" {
  count = var.create_static_assets_bucket ? 1 : 0

  bucket = aws_s3_bucket.static_assets[0].id

  server_side_encryption_configuration {
    rule {
      apply_server_side_encryption_by_default {
        kms_master_key_id = aws_kms_key.s3[0].arn
        sse_algorithm     = "aws:kms"
      }
      bucket_key_enabled = true
    }
  }
}

resource "aws_s3_bucket_public_access_block" "static_assets" {
  count = var.create_static_assets_bucket ? 1 : 0

  bucket = aws_s3_bucket.static_assets[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Backups Bucket
resource "aws_s3_bucket" "backups" {
  count = var.create_backups_bucket ? 1 : 0

  bucket        = "${var.name_prefix}-backups-${random_id.backups_suffix[0].hex}"
  force_destroy = var.environment != "prod"

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-backups"
    Type = "Backups"
  })
}

resource "random_id" "backups_suffix" {
  count = var.create_backups_bucket ? 1 : 0
  byte_length = 4
}

resource "aws_s3_bucket_versioning" "backups" {
  count = var.create_backups_bucket ? 1 : 0

  bucket = aws_s3_bucket.backups[0].id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_encryption" "backups" {
  count = var.create_backups_bucket ? 1 : 0

  bucket = aws_s3_bucket.backups[0].id

  server_side_encryption_configuration {
    rule {
      apply_server_side_encryption_by_default {
        kms_master_key_id = aws_kms_key.s3[0].arn
        sse_algorithm     = "aws:kms"
      }
      bucket_key_enabled = true
    }
  }
}

resource "aws_s3_bucket_public_access_block" "backups" {
  count = var.create_backups_bucket ? 1 : 0

  bucket = aws_s3_bucket.backups[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# KMS Key for S3 encryption
resource "aws_kms_key" "s3" {
  count = var.create_static_assets_bucket || var.create_backups_bucket ? 1 : 0

  description             = "KMS key for S3 bucket encryption"
  deletion_window_in_days = var.environment == "prod" ? 30 : 7

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-s3-kms"
  })
}

resource "aws_kms_alias" "s3" {
  count = var.create_static_assets_bucket || var.create_backups_bucket ? 1 : 0

  name          = "alias/${var.name_prefix}-s3"
  target_key_id = aws_kms_key.s3[0].key_id
}

# Lifecycle policies for static assets
resource "aws_s3_bucket_lifecycle_configuration" "static_assets" {
  count = var.create_static_assets_bucket ? 1 : 0

  bucket = aws_s3_bucket.static_assets[0].id

  rule {
    id     = "static_assets_lifecycle"
    status = "Enabled"

    # Transition to IA after 30 days
    transition {
      days          = 30
      storage_class = "STANDARD_IA"
    }

    # Transition to Glacier after 90 days
    transition {
      days          = 90
      storage_class = "GLACIER"
    }

    # Transition to Deep Archive after 365 days
    transition {
      days          = 365
      storage_class = "DEEP_ARCHIVE"
    }

    # Delete old versions after 2555 days (7 years)
    noncurrent_version_expiration {
      noncurrent_days = 2555
    }

    # Delete incomplete multipart uploads after 7 days
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

# S3 Bucket Policy for Static Assets (CloudFront access)
resource "aws_s3_bucket_policy" "static_assets" {
  count = var.create_static_assets_bucket ? 1 : 0

  bucket = aws_s3_bucket.static_assets[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowCloudFrontServicePrincipal"
        Effect = "Allow"
        Principal = {
          AWS = var.cloudfront_oai_iam_arn
        }
        Action   = "s3:GetObject"
        Resource = "${aws_s3_bucket.static_assets[0].arn}/*"
      },
      {
        Sid    = "AllowCloudFrontServicePrincipalListBucket"
        Effect = "Allow"
        Principal = {
          AWS = var.cloudfront_oai_iam_arn
        }
        Action   = "s3:ListBucket"
        Resource = aws_s3_bucket.static_assets[0].arn
      }
    ]
  })
}

# CORS configuration for static assets
resource "aws_s3_bucket_cors_configuration" "static_assets" {
  count = var.create_static_assets_bucket ? 1 : 0

  bucket = aws_s3_bucket.static_assets[0].id

  cors_rule {
    allowed_headers = ["*"]
    allowed_methods = ["GET", "HEAD"]
    allowed_origins = ["https://${var.domain_name}"]
    expose_headers  = ["ETag"]
    max_age_seconds = 3000
  }
}

# S3 Bucket notification for backups
resource "aws_s3_bucket_notification" "backups" {
  count = var.create_backups_bucket && var.backup_notification_topic_arn != null ? 1 : 0

  bucket = aws_s3_bucket.backups[0].id

  topic {
    topic_arn = var.backup_notification_topic_arn
    events    = ["s3:ObjectCreated:*"]
  }
}

# CloudWatch Metrics for S3 buckets
resource "aws_s3_bucket_metric" "static_assets" {
  count = var.create_static_assets_bucket ? 1 : 0

  bucket = aws_s3_bucket.static_assets[0].id
  name   = "static-assets-metrics"
}

resource "aws_s3_bucket_metric" "backups" {
  count = var.create_backups_bucket ? 1 : 0

  bucket = aws_s3_bucket.backups[0].id
  name   = "backups-metrics"
}

# S3 Bucket logging for static assets
resource "aws_s3_bucket_logging" "static_assets" {
  count = var.create_static_assets_bucket && var.create_access_logs_bucket ? 1 : 0

  bucket = aws_s3_bucket.static_assets[0].id

  target_bucket = aws_s3_bucket.access_logs[0].id
  target_prefix = "static-assets-logs/"
}

# Access logs bucket (optional)
resource "aws_s3_bucket" "access_logs" {
  count = var.create_access_logs_bucket ? 1 : 0

  bucket        = "${var.name_prefix}-access-logs-${random_id.logs_suffix[0].hex}"
  force_destroy = var.environment != "prod"

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-access-logs"
    Type = "AccessLogs"
  })
}

resource "random_id" "logs_suffix" {
  count = var.create_access_logs_bucket ? 1 : 0
  byte_length = 4
}

resource "aws_s3_bucket_encryption" "access_logs" {
  count = var.create_access_logs_bucket ? 1 : 0

  bucket = aws_s3_bucket.access_logs[0].id

  server_side_encryption_configuration {
    rule {
      apply_server_side_encryption_by_default {
        sse_algorithm = "AES256"
      }
    }
  }
}

resource "aws_s3_bucket_public_access_block" "access_logs" {
  count = var.create_access_logs_bucket ? 1 : 0

  bucket = aws_s3_bucket.access_logs[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}