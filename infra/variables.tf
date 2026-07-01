variable "aws_region" {
  description = "AWS region for all resources. Must be an approved region per governance/data-residency.md #7."
  type        = string
  default     = "eu-west-1"
}

variable "environment" {
  type    = string
  default = "demo"
}

variable "owner" {
  type    = string
  default = "platform-team"
}

variable "cost_center" {
  type    = string
  default = "CC-1234"
}

locals {
  required_tags = {
    Owner       = var.owner
    CostCenter  = var.cost_center
    Environment = var.environment
  }
}
