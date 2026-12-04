resource "aws_lb" "kubernetes_api" {
  name               = "${var.project_name}-api-nlb"
  internal           = false
  load_balancer_type = "network"

  subnets         = var.public_subnet_ids
  security_groups = [var.nlb_sg_id]

  enable_cross_zone_load_balancing = true
  enable_deletion_protection       = false

  tags = {
    Name    = "${var.project_name}-api-nlb"
    Project = var.project_name
  }
}

resource "aws_lb_target_group" "control_plane" {
  name        = "${var.project_name}-api-tg"
  port        = 6443
  protocol    = "TCP"
  vpc_id      = var.vpc_id
  target_type = "instance"

  # Disable client IP preservation to avoid NLB hairpinning issues.
  preserve_client_ip = false

  health_check {
    enabled  = true
    protocol = "TCP"
    port     = "traffic-port"
  }

  tags = {
    Name    = "${var.project_name}-api-tg"
    Project = var.project_name
  }
}

resource "aws_lb_target_group_attachment" "control_plane" {
  count            = length(var.control_plane_instance_ids)
  target_group_arn = aws_lb_target_group.control_plane.arn
  target_id        = var.control_plane_instance_ids[count.index]
  port             = 6443
}

resource "aws_lb_listener" "kubernetes_api" {
  load_balancer_arn = aws_lb.kubernetes_api.arn
  port              = 6443
  protocol          = "TCP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.control_plane.arn
  }
}
