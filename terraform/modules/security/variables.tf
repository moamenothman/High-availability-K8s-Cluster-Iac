variable "project_name" {
  description = "Project identifier"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID where security groups will be created"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR allowed to access the Kubernetes API through the NLB"
  type        = string
}

variable "admin_cidr" {
  description = "Administrator public IP in CIDR notation"
  type        = string
}
