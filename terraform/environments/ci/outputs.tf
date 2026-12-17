# `make ci-config` prints these values, ready to copy into GitHub.

output "aws_region" {
  description = "AWS region. Copy to the GitHub variable AWS_REGION."
  value       = var.aws_region
}

output "owner" {
  description = "The owner tag. Copy to the GitHub variable TF_OWNER."
  value       = var.owner
}

output "gha_push_role_arn" {
  description = "The role that can push images. Copy to the GitHub variable AWS_ROLE_ARN."
  value       = module.github_oidc.push_role_arn
}

output "gha_plan_role_arn" {
  description = "The read-only role. Copy to the GitHub variable AWS_PLAN_ROLE_ARN."
  value       = module.github_oidc.plan_role_arn
}

output "ecr_repository_url" {
  description = "Address of the registry, used to push and pull images."
  value       = module.registry.repository_url
}

output "ecr_registry" {
  description = "The first part of the registry address, used to log in."
  value       = split("/", module.registry.repository_url)[0]
}

output "github_repository" {
  description = "The repository that can use AWS."
  value       = var.github_repository
}

output "repository_claim" {
  description = "How GitHub names this repository when it asks AWS for access."
  value       = module.github_oidc.repository_claim
}

output "cosign_certificate_identity" {
  description = "The signer's identity. Both files in policies/ must use this exact value."
  value       = module.github_oidc.workflow_identity
}

output "cosign_certificate_oidc_issuer" {
  description = "Who confirms the signer's identity. Always GitHub."
  value       = "https://token.actions.githubusercontent.com"
}
