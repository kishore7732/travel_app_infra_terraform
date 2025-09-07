# environments/dev.tfvars
environment = "dev"
aws_region  = "eu-west-2"

# VPC Configuration
vpc_cidr             = "10.2.0.0/16"
public_subnet_cidrs  = ["10.2.1.0/24", "10.2.2.0/24"]
private_subnet_cidrs = ["10.2.11.0/24", "10.2.12.0/24"]

# RDS Configuration - Development
db_instance_class    = "db.t3.micro"
db_allocated_storage = 20
db_storage_type      = "gp3"
db_engine_version    = "8.0"

# ElastiCache Configuration - Development
redis_node_type = "cache.t3.micro"

# ECS Configuration - Development
ecs_cpu    = 256
ecs_memory = 512

# Domain
domain_name = "dev.travel365.co.uk"

# Security
uk_only_access = false

# Monitoring
notification_email = "dev@travel365.co.uk"
