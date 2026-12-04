resource "aws_security_group" "cluster_internal" {
  name        = "${var.project_name}-cluster-internal-sg"
  description = "Internal communication between Kubernetes nodes"
  vpc_id      = var.vpc_id

  ingress {
    description = "Allow all traffic between cluster nodes"
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    self        = true
  }

  egress {
    description = "Allow outbound traffic"
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "${var.project_name}-cluster-internal-sg"
    Project = var.project_name
  }
}

resource "aws_security_group" "ssh" {
  name        = "${var.project_name}-ssh-sg"
  description = "Restricted SSH access for administrators"
  vpc_id      = var.vpc_id

  ingress {
    description = "SSH from administrator IP only"
    protocol    = "tcp"
    from_port   = 22
    to_port     = 22
    cidr_blocks = [var.admin_cidr]
  }

  egress {
    description = "Allow outbound traffic"
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "${var.project_name}-ssh-sg"
    Project = var.project_name
  }
}

resource "aws_security_group" "nlb" {
  name        = "${var.project_name}-nlb-sg"
  description = "Restricted Kubernetes API access through Network Load Balancer"
  vpc_id      = var.vpc_id

  ingress {
    description = "Kubernetes API from administrator"
    protocol    = "tcp"
    from_port   = 6443
    to_port     = 6443
    cidr_blocks = [var.admin_cidr]
  }

  ingress {
    description = "Kubernetes API from internal VPC nodes"
    protocol    = "tcp"
    from_port   = 6443
    to_port     = 6443
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    description = "Allow outbound traffic to control plane targets"
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "${var.project_name}-nlb-sg"
    Project = var.project_name
  }
}

resource "aws_security_group" "control_plane" {
  name        = "${var.project_name}-control-plane-sg"
  description = "Kubernetes control plane access"
  vpc_id      = var.vpc_id

  ingress {
    description     = "Kubernetes API from cluster nodes"
    protocol        = "tcp"
    from_port       = 6443
    to_port         = 6443
    security_groups = [aws_security_group.cluster_internal.id]
  }

  ingress {
    description     = "Kubernetes API from Network Load Balancer"
    protocol        = "tcp"
    from_port       = 6443
    to_port         = 6443
    security_groups = [aws_security_group.nlb.id]
  }

  egress {
    description = "Allow outbound traffic"
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "${var.project_name}-control-plane-sg"
    Project = var.project_name
  }
}
