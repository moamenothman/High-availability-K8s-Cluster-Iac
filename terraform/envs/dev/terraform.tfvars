aws_region   = "eu-north-1"
project_name = "kubernetes-aws"

vpc_cidr = "10.1.0.0/16"

public_subnet_cidrs = [
  "10.1.1.0/24",
  "10.1.2.0/24",
  "10.1.3.0/24"
]

admin_cidr = "102.188.41.18/32"
