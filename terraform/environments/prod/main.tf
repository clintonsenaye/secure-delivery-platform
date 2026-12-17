# A production-sized version of dev. It is only previewed, never created, and
# the Makefile blocks `apply`. Previewing it on every pull request shows that
# the modules also work at this size.

locals {
  name_prefix = "${var.project_name}-${var.environment}"
}

module "network" {
  source = "../../modules/network"

  name_prefix = local.name_prefix
  aws_region  = var.aws_region
  vpc_cidr    = var.vpc_cidr
  az_count    = 2

  # Use 2 for a real production system. It costs about $36 a month more.
  nat_gateway_count = var.nat_gateway_count

  # Keep a record of network traffic.
  enable_flow_logs        = true
  flow_log_retention_days = 30
}

module "cluster" {
  source = "../../modules/cluster"

  cluster_name       = local.name_prefix
  cluster_version    = var.cluster_version
  private_subnet_ids = module.network.private_subnet_ids

  # Never open the cluster to the whole internet.
  public_access_cidrs = var.public_access_cidrs

  log_retention_days = 30

  # Larger servers that AWS does not take back
  node_instance_types = ["t3.medium"]
  node_capacity_type  = "ON_DEMAND"
  node_disk_size      = 30
  node_min_size       = 2
  node_desired_size   = 2
  node_max_size       = 4

  node_labels = {
    environment = var.environment
  }

  enable_ssm_access = true
}

module "registry" {
  source = "../../modules/registry"

  repository_name      = "${local.name_prefix}/app"
  image_tag_mutability = "IMMUTABLE"
  scan_on_push         = true
  untagged_expiry_days = 14

  # Keep more old images, so older versions can be restored.
  max_tagged_images = 100

  # Refuse to delete the registry while it still holds images.
  force_delete = false
}
