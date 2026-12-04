output "vpc_id" {
  value = module.network.vpc_id
}

output "public_subnet_ids" {
  value = module.network.public_subnet_ids
}

output "availability_zones" {
  value = module.network.availability_zones
}

output "cluster_internal_sg_id" {
  value = module.security.cluster_internal_sg_id
}

output "ssh_sg_id" {
  value = module.security.ssh_sg_id
}

output "control_plane_sg_id" {
  value = module.security.control_plane_sg_id
}

output "nlb_sg_id" {
  value = module.security.nlb_sg_id
}

output "control_plane_public_ips" {
  value = module.compute.control_plane_public_ips
}

output "control_plane_private_ips" {
  value = module.compute.control_plane_private_ips
}

output "worker_public_ips" {
  value = module.compute.worker_public_ips
}

output "worker_private_ips" {
  value = module.compute.worker_private_ips
}

output "kubernetes_api_endpoint" {
  description = "Stable Kubernetes API endpoint for kubeadm controlPlaneEndpoint"
  value       = "${module.load_balancer.dns_name}:6443"
}

output "kubernetes_api_url" {
  description = "HTTPS URL of the Kubernetes API endpoint"
  value       = "https://${module.load_balancer.dns_name}:6443"
}

output "nlb_dns_name" {
  value = module.load_balancer.dns_name
}

output "nlb_arn" {
  value = module.load_balancer.arn
}

output "nlb_target_group_arn" {
  value = module.load_balancer.target_group_arn
}
