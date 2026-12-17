variable "aws_region" {
  description = "AWS region to use."
  type        = string
  default     = "eu-west-2"
}

variable "project_name" {
  description = "Short name of the project. It starts every name in AWS."
  type        = string
  default     = "secure-delivery"
}

variable "owner" {
  description = "Who to ask about these resources. Added to everything as a tag."
  type        = string
}

variable "github_repository" {
  description = "The only repository that can use AWS, as owner/name."
  type        = string
}

variable "github_owner_id" {
  description = "ID number of the repository's owner. Get it with: gh api repos/OWNER/NAME --jq .owner.id"
  type        = string
}

variable "github_repository_id" {
  description = "ID number of the repository. Get it with: gh api repos/OWNER/NAME --jq .id"
  type        = string
}

variable "state_bucket_arn" {
  description = "The bucket that stores Terraform's state. Get it with: terraform -chdir=terraform/bootstrap output -raw state_bucket_arn"
  type        = string
}

variable "create_github_oidc_provider" {
  description = "Set to false if your AWS account already trusts GitHub. An account can do this only once."
  type        = bool
  default     = true
}
