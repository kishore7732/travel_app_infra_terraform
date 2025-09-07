# modules/cloudfront/outputs.tf
output "distribution_id" {
  description = "CloudFront distribution ID"
  value       = aws_cloudfront_distribution.main.id
}

output "distribution_arn" {
  description = "CloudFront distribution ARN"
  value       = aws_cloudfront_distribution.main.arn
}

output "domain_name" {
  description = "CloudFront distribution domain name"
  value       = aws_cloudfront_distribution.main.domain_name
}

output "hosted_zone_id" {
  description = "CloudFront distribution hosted zone ID"
  value       = aws_cloudfront_distribution.main.hosted_zone_id
}

output "origin_access_identity_iam_arn" {
  description = "CloudFront origin access identity IAM ARN"
  value       = aws_cloudfront_origin_access_identity.main.iam_arn
}

output "origin_access_identity_s3_canonical_user_id" {
  description = "CloudFront origin access identity S3 canonical user ID"
  value       = aws_cloudfront_origin_access_identity.main.s3_canonical_user_id
}

output "logs_bucket" {
  description = "S3 bucket for CloudFront logs"
  value       = aws_s3_bucket.cloudfront_logs.id
}