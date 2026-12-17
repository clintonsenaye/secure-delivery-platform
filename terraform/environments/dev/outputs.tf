# `make kubeconfig` uses the region and the cluster name.

output "aws_region" {
  description = "AWS region."
  value       = var.aws_region
}

output "cluster_name" {
  description = "Name of the cluster."
  value       = module.cluster.cluster_name
}

output "cluster_endpoint" {
  description = "Web address of the cluster."
  value       = module.cluster.cluster_endpoint
}

output "ecr_repository_url" {
  description = "Address of the registry, used to push and pull images."
  value       = module.registry.repository_url
}
