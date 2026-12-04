variable "project_name" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "worker_instance_type" {
  type    = string
  default = "m7i-flex.large"
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "cluster_internal_sg_id" {
  type = string
}

variable "ssh_sg_id" {
  type = string
}

variable "control_plane_sg_id" {
  type = string
}

variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/kubernetes-aws.pub"
}
