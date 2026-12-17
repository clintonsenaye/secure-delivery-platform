output "cluster_name" {
  description = "Name of the cluster."
  value       = aws_eks_cluster.main.name
}

output "cluster_endpoint" {
  description = "Web address of the cluster."
  value       = aws_eks_cluster.main.endpoint
}
