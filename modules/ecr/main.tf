# modules/ecr/main.tf

# ECR Repositories
resource "aws_ecr_repository" "repositories" {
  for_each = toset(var.repositories)

  name                 = "${var.name_prefix}-${each.value}"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = var.scan_on_push
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-${each.value}"
  })
}

# ECR Lifecycle Policies
resource "aws_ecr_lifecycle_policy" "repositories" {
  for_each = aws_ecr_repository.repositories

  repository = each.value.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Keep last ${var.max_image_count} images"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["v"]
          countType     = "imageCountMoreThan"
          countNumber   = var.max_image_count
        }
        action = {
          type = "expire"
        }
      },
      {
        rulePriority = 2
        description  = "Keep last ${var.max_image_count} untagged images"
        selection = {
          tagStatus   = "untagged"
          countType   = "imageCountMoreThan"
          countNumber = var.max_image_count
        }
        action = {
          type = "expire"
        }
      },
      {
        rulePriority = 3
        description  = "Delete images older than ${var.image_expiry_days} days"
        selection = {
          tagStatus   = "any"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = var.image_expiry_days
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}

# ECR Repository Policies
resource "aws_ecr_repository_policy" "repositories" {
  for_each = aws_ecr_repository.repositories

  repository = each.value.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowPull"
        Effect = "Allow"
        Principal = {
          AWS = [
            "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
          ]
        }
        Action = [
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetRepositoryPolicy",
          "ecr:DescribeRepositories",
          "ecr:ListImages",
          "ecr:DescribeImages",
          "ecr:BatchGetRepositoryScanningConfiguration",
          "ecr:GetLifecyclePolicy",
          "ecr:GetLifecyclePolicyPreview",
          "ecr:ListTagsForResource",
          "ecr:DescribeImageScanFindings"
        ]
      },
      {
        Sid    = "AllowPush"
        Effect = "Allow"
        Principal = {
          AWS = [
            "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
          ]
        }
        Action = [
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:BatchCheckLayerAvailability",
          "ecr:PutImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:BatchDeleteImage"
        ]
      }
    ]
  })
}

# Data source for AWS caller identity
data "aws_caller_identity" "current" {}

# CloudWatch Log Group for ECR scan results
resource "aws_cloudwatch_log_group" "ecr_scan_results" {
  for_each = aws_ecr_repository.repositories

  name              = "/aws/ecr/${each.value.name}/scan-results"
  retention_in_days = var.log_retention_days

  tags = var.tags
}

# EventBridge rule for ECR scan completion
resource "aws_cloudwatch_event_rule" "ecr_scan_complete" {
  for_each = var.enable_scan_notifications ? aws_ecr_repository.repositories : {}

  name        = "${var.name_prefix}-ecr-scan-complete-${each.key}"
  description = "Capture ECR scan completion events"

  event_pattern = jsonencode({
    source      = ["aws.ecr"]
    detail-type = ["ECR Image Scan"]
    detail = {
      repository-name = [each.value.name]
      scan-status     = ["COMPLETE"]
    }
  })

  tags = var.tags
}

# EventBridge target for scan notifications
resource "aws_cloudwatch_event_target" "ecr_scan_sns" {
  for_each = aws_cloudwatch_event_rule.ecr_scan_complete

  rule      = each.value.name
  target_id = "SendToSNS"
  arn       = var.notification_topic_arn

  input_transformer {
    input_paths = {
      repository = "$.detail.repository-name"
      status     = "$.detail.scan-status"
      findings   = "$.detail.finding-counts"
    }
    input_template = jsonencode({
      message = "ECR Scan completed for repository: <repository>\nStatus: <status>\nFindings: <findings>"
    })
  }
}