output "dns_name" {
  description = "DNS name of the Kubernetes API Network Load Balancer"
  value       = aws_lb.kubernetes_api.dns_name
}

output "arn" {
  description = "Network Load Balancer ARN"
  value       = aws_lb.kubernetes_api.arn
}

output "target_group_arn" {
  description = "Kubernetes API target group ARN"
  value       = aws_lb_target_group.control_plane.arn
}

output "zone_id" {
  description = "Network Load Balancer hosted zone ID"
  value       = aws_lb.kubernetes_api.zone_id
}
