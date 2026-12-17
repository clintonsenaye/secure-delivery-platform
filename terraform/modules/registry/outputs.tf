output "repository_url" {
  description = "Address of the registry, used to push and pull images."
  value       = aws_ecr_repository.app.repository_url
}

output "repository_arn" {
  description = "AWS ID of the registry, used to write permissions."
  value       = aws_ecr_repository.app.arn
}
