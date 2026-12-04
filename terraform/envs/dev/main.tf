module "network" {
  source = "../../modules/network"

  project_name        = var.project_name
  vpc_cidr            = var.vpc_cidr
  public_subnet_cidrs = var.public_subnet_cidrs
}

module "security" {
  source = "../../modules/security"

  project_name = var.project_name
  vpc_id       = module.network.vpc_id
  vpc_cidr     = var.vpc_cidr
  admin_cidr   = var.admin_cidr
}

module "compute" {
  source = "../../modules/compute"

  project_name           = var.project_name
  aws_region             = var.aws_region
  worker_instance_type   = var.worker_instance_type
  public_subnet_ids      = module.network.public_subnet_ids
  cluster_internal_sg_id = module.security.cluster_internal_sg_id
  ssh_sg_id              = module.security.ssh_sg_id
  control_plane_sg_id    = module.security.control_plane_sg_id
  ssh_public_key_path    = var.ssh_public_key_path
}

module "load_balancer" {
  source = "../../modules/load-balancer"

  project_name               = var.project_name
  vpc_id                     = module.network.vpc_id
  public_subnet_ids          = module.network.public_subnet_ids
  nlb_sg_id                  = module.security.nlb_sg_id
  control_plane_instance_ids = module.compute.control_plane_instance_ids
}
