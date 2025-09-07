# main.tf - Root module configuration
terraform {
  required_version = ">= 1.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
  
  # Backend configuration for state management
  backend "s3" {
    bucket         = "travel365-terraform-state-bucket"
    key            = "travel365/terraform.tfstate"
    region         = "eu-west-2"
    encrypt        = true
    dynamodb_table = "travel365-terraform-locks"
  }
}

provider "aws" {
  region = var.aws_region
  
  default_tags {
    tags = {
      Project     = "Travel365"
      Environment = var.environment
      ManagedBy   = "Terraform"
      Owner       = "DevOps"
    }
  }
}

# Data sources
data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_caller_identity" "current" {}

# Local values
locals {
  name_prefix = "${var.project_name}-${var.environment}"
  
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
  
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

# VPC Module
module "vpc" {
  source = "./modules/vpc"
  
  name_prefix = local.name_prefix
  vpc_cidr    = var.vpc_cidr
  azs         = local.azs
  
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  
  enable_nat_gateway = true
  enable_vpn_gateway = false
  
  tags = local.common_tags
}

# Security Groups Module
module "security_groups" {
  source = "./modules/security"
  
  name_prefix = local.name_prefix
  vpc_id      = module.vpc.vpc_id
  vpc_cidr    = var.vpc_cidr
  
  tags = local.common_tags
}

# RDS Module
module "rds" {
  source = "./modules/rds"
  
  name_prefix = local.name_prefix
  
  # Database configuration
  engine_version    = var.db_engine_version
  instance_class    = var.db_instance_class
  allocated_storage = var.db_allocated_storage
  storage_type      = var.db_storage_type
  
  db_name  = var.db_name
  username = var.db_username
  
  # Networking
  vpc_id                = module.vpc.vpc_id
  subnet_ids            = module.vpc.private_subnet_ids
  vpc_security_group_ids = [module.security_groups.rds_security_group_id]
  
  # Backup and maintenance
  backup_retention_period = var.environment == "prod" ? 30 : 7
  backup_window          = "03:00-04:00"
  maintenance_window     = "sun:04:00-sun:05:00"
  
  # Multi-AZ for production
  multi_az = var.environment == "prod" ? true : false
  
  # Encryption
  storage_encrypted = true
  
  # Deletion protection for production
  deletion_protection = var.environment == "prod" ? true : false
  
  # Environment-specific settings
  environment = var.environment
  
  tags = local.common_tags
}

# ElastiCache Module
module "elasticache" {
  source = "./modules/elasticache"
  
  name_prefix = local.name_prefix
  
  # Cluster configuration
  node_type           = var.redis_node_type
  num_cache_nodes     = var.environment == "prod" ? 2 : 1
  parameter_group     = "default.redis7"
  port                = 6379
  
  # Networking
  subnet_ids         = module.vpc.private_subnet_ids
  security_group_ids = [module.security_groups.elasticache_security_group_id]
  
  # Backup configuration
  snapshot_retention_limit = var.environment == "prod" ? 7 : 1
  snapshot_window         = "05:00-07:00"
  
  # Environment settings
  environment = var.environment
  
  tags = local.common_tags
}

# ECR Module
module "ecr" {
  source = "./modules/ecr"
  
  name_prefix = local.name_prefix
  
  repositories = [
    "travel365-app"
  ]
  
  # Image scanning
  scan_on_push = true
  
  # Lifecycle policy
  max_image_count = var.environment == "prod" ? 10 : 5
  
  tags = local.common_tags
}

# ECS Module
module "ecs" {
  source = "./modules/ecs"
  
  name_prefix = local.name_prefix
  
  # VPC Configuration
  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnet_ids
  
  # Load Balancer
  alb_arn                = module.alb.alb_arn
  alb_target_group_arn   = module.alb.target_group_arn
  alb_security_group_id  = module.security_groups.alb_security_group_id
  
  # Task Configuration
  cpu    = var.ecs_cpu
  memory = var.ecs_memory
  
  # Container Configuration
  container_image = "${module.ecr.repository_urls["travel365-app"]}:latest"
  container_port  = 80
  
  # Environment Variables
  environment_variables = [
    {
      name  = "APP_ENV"
      value = var.environment
    },
    {
      name  = "DB_HOST"
      value = module.rds.endpoint
    },
    {
      name  = "DB_DATABASE"
      value = var.db_name
    },
    {
      name  = "DB_USERNAME"
      value = var.db_username
    },
    {
      name  = "REDIS_HOST"
      value = module.elasticache.primary_endpoint
    },
    {
      name  = "REDIS_PORT"
      value = "6379"
    }
  ]
  
  # Secrets (stored in AWS Secrets Manager)
  secrets = [
    {
      name      = "DB_PASSWORD"
      valueFrom = module.rds.password_secret_arn
    },
    {
      name      = "APP_KEY"
      valueFrom = aws_secretsmanager_secret.app_key.arn
    }
  ]
  
  # Auto Scaling Configuration
  min_capacity = var.environment == "prod" ? 2 : 1
  max_capacity = var.environment == "prod" ? 9 : 3
  
  # Auto scaling policies
  cpu_target_value    = 70.0
  memory_target_value = 80.0
  
  # Security Groups
  security_group_ids = [module.security_groups.ecs_security_group_id]
  
  # Environment
  environment = var.environment
  
  tags = local.common_tags
  
  depends_on = [module.rds, module.elasticache]
}

# Application Load Balancer Module
module "alb" {
  source = "./modules/alb"
  
  name_prefix = local.name_prefix
  
  # VPC Configuration
  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.public_subnet_ids
  
  # Security Groups
  security_group_ids = [module.security_groups.alb_security_group_id]
  
  # SSL Configuration
  domain_name = var.domain_name
  
  # Health Check
  health_check_path = "/health"
  
  environment = var.environment
  
  tags = local.common_tags
}

# CloudFront Module
module "cloudfront" {
  source = "./modules/cloudfront"
  
  name_prefix = local.name_prefix
  
  # Origin configuration
  alb_domain_name = module.alb.dns_name
  
  # Domain configuration
  domain_name = var.domain_name
  
  # S3 bucket for static assets
  s3_bucket_domain = module.s3.bucket_domain_name
  
  # Environment
  environment = var.environment
  
  tags = local.common_tags
  
  depends_on = [module.alb]
}

# S3 Module
module "s3" {
  source = "./modules/s3"
  
  name_prefix = local.name_prefix
  
  # Bucket configuration
  create_static_assets_bucket = true
  create_backups_bucket      = true
  
  # Environment
  environment = var.environment
  
  tags = local.common_tags
}

# WAF Module
module "waf" {
  source = "./modules/waf"
  
  name_prefix = local.name_prefix
  
  # CloudFront Association
  cloudfront_arn = module.cloudfront.distribution_arn
  
  # UK IP restriction
  uk_only_access = var.uk_only_access
  
  environment = var.environment
  
  tags = local.common_tags
  
  depends_on = [module.cloudfront]
}

# Route53 Module
module "route53" {
  source = "./modules/route53"
  
  domain_name = var.domain_name
  
  # CloudFront configuration
  cloudfront_domain_name = module.cloudfront.domain_name
  cloudfront_zone_id     = module.cloudfront.hosted_zone_id
  
  # ALB configuration (for direct access if needed)
  alb_domain_name = module.alb.dns_name
  alb_zone_id     = module.alb.zone_id
  
  tags = local.common_tags
  
  depends_on = [module.cloudfront]
}

# Monitoring Module
module "monitoring" {
  source = "./modules/monitoring"
  
  name_prefix = local.name_prefix
  
  # ECS Configuration
  ecs_cluster_name = module.ecs.cluster_name
  ecs_service_name = module.ecs.service_name
  
  # RDS Configuration
  rds_instance_id = module.rds.instance_id
  
  # ElastiCache Configuration
  elasticache_cluster_id = module.elasticache.cluster_id
  
  # ALB Configuration
  alb_arn_suffix = module.alb.arn_suffix
  target_group_arn_suffix = module.alb.target_group_arn_suffix
  
  # CloudFront Configuration
  cloudfront_distribution_id = module.cloudfront.distribution_id
  
  # Notification email
  notification_email = var.notification_email
  
  environment = var.environment
  
  tags = local.common_tags
}

# Secrets Manager
resource "aws_secretsmanager_secret" "app_key" {
  name                    = "${local.name_prefix}-app-key"
  description            = "Laravel Application Key"
  recovery_window_in_days = var.environment == "prod" ? 30 : 0
  
  tags = local.common_tags
}

resource "aws_secretsmanager_secret_version" "app_key" {
  secret_id     = aws_secretsmanager_secret.app_key.id
  secret_string = var.app_key
}
