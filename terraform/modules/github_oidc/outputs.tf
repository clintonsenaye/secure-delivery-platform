output "push_role_arn" {
  description = "The role that can push images."
  value       = aws_iam_role.push.arn
}

output "plan_role_arn" {
  description = "The read-only role, used for pull requests."
  value       = aws_iam_role.plan.arn
}

output "repository_claim" {
  description = "How GitHub names this repository when it asks AWS for access."
  value       = local.repository_claim
}

output "workflow_identity" {
  description = "The signer's identity. Both files in policies/ must use this exact value."
  value       = "https://github.com/${var.github_repository}/.github/workflows/build-sign-attest.yml@refs/heads/main"
}
