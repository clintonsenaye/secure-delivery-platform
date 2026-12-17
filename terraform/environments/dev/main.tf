# A small, real cloud cluster for testing. Costs about $0.18 an hour. Run `make
# destroy ENV=dev` when you finish.

locals {
  name_prefix = "${var.project_name}-${var.environment}"
}

# The private network
module "network" {
  source = "../../modules/network"

  name_prefix = local.name_prefix
  aws_region  = var.aws_region
  vpc_cidr    = var.vpc_cidr
  az_count    = 2

  # One shared NAT gateway, to save money. Use 2 for more reliability.
  nat_gateway_count = var.nat_gateway_count

  # Off in dev, to save money.
  enable_flow_logs = false
}

# The Kubernetes cluster
module "cluster" {
  source = "../../modules/cluster"

  cluster_name       = local.name_prefix
  cluster_version    = var.cluster_version
  private_subnet_ids = module.network.private_subnet_ids

  # Your own internet address. Set it in terraform.tfvars.
  public_access_cidrs = var.public_access_cidrs

  log_retention_days = 7

  # Small, cheap servers
  node_instance_types = ["t3.small", "t3a.small"] # two types improves spot availability
  node_capacity_type  = "SPOT"
  node_disk_size      = 20
  node_min_size       = 1
  node_desired_size   = 2
  node_max_size       = 3

  node_labels = {
    environment = var.environment
  }

  enable_ssm_access = true
}

# The image registry
module "registry" {
  source = "../../modules/registry"

  repository_name = "${local.name_prefix}/app"

  # Image tags cannot be reused.
  image_tag_mutability = "IMMUTABLE"
  scan_on_push         = true
  untagged_expiry_days = 14
  max_tagged_images    = 30

  # Dev only: allow the registry to be deleted with images inside.
  force_delete = true
}
