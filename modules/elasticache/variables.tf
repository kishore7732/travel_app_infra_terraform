# modules/elasticache/variables.tf
variable "name_prefix" {
  description = "Name prefix for resources"
  type        = string
}

variable "node_type" {
  description = "ElastiCache node type"
  type        = string
  default     = "cache.t3.micro"
}

variable "num_cache_nodes" {
  description = "Number of cache nodes in the cluster"
  type        = number
  default     = 1
}

variable "parameter_group" {
  description = "ElastiCache parameter group"
  type        = string
  default     = "default.redis7"
}

variable "port" {
  description = "Port number for the cache cluster"
  type        = number
  default     = 6379
}

variable "subnet_ids" {
  description = "List of subnet IDs"
  type        = list(string)
}

variable "security_group_ids" {
  description = "List of security group IDs"
  type        = list(string)
}

variable "snapshot_retention_limit" {
  description = "Number of days to retain automatic snapshots"
  type        = number
  default     = 1
}

variable "snapshot_window" {
  description = "Daily time range for snapshots"
  type        = string
  default     = "05:00-07:00"
}

variable "auth_token" {
  description = "Auth token for Redis AUTH"
  type        = string
  default     = null
  sensitive   = true
}

variable "notification_topic_arn" {
  description = "SNS topic ARN for notifications"
  type        = string
  default     = null
}

variable "alarm_actions" {
  description = "List of alarm actions"
  type        = list(string)
  default     = []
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
