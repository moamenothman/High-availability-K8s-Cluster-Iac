output "cluster_internal_sg_id" {
  description = "Security group for internal cluster communication"
  value       = aws_security_group.cluster_internal.id
}

output "ssh_sg_id" {
  description = "Security group for restricted SSH access"
  value       = aws_security_group.ssh.id
}

output "control_plane_sg_id" {
  description = "Security group for Kubernetes control plane nodes"
  value       = aws_security_group.control_plane.id
}

output "nlb_sg_id" {
  description = "Security group for Kubernetes API Network Load Balancer"
  value       = aws_security_group.nlb.id
}
