variable "project_name" {
  description = "Project identifier"
  type        = string
}

variable "vpc_id" {
  description = "VPC where the NLB target group will be created"
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnets for the internet-facing NLB"
  type        = list(string)
}

variable "nlb_sg_id" {
  description = "Security group attached to the NLB"
  type        = string
}

variable "control_plane_instance_ids" {
  description = "Control plane EC2 instance IDs registered as NLB targets"
  type        = list(string)
}
