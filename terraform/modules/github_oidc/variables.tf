variable "name_prefix" {
  description = "Start of every name, for example secure-delivery-ci."
  type        = string
}

variable "github_repository" {
  description = "The only repository that can use these roles, as owner/name."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$", var.github_repository))
    error_message = "github_repository must look like owner/name."
  }
}

# Permanent ID numbers from GitHub. They are text, because they are names, not
# amounts.

variable "github_owner_id" {
  description = "ID number of the repository's owner."
  type        = string

  validation {
    condition     = can(regex("^[0-9]+$", var.github_owner_id))
    error_message = "github_owner_id must contain only digits. Get it with: gh api repos/OWNER/NAME --jq .owner.id"
  }
}

variable "github_repository_id" {
  description = "ID number of the repository."
  type        = string

  validation {
    condition     = can(regex("^[0-9]+$", var.github_repository_id))
    error_message = "github_repository_id must contain only digits. Get it with: gh api repos/OWNER/NAME --jq .id"
  }
}

variable "ecr_repository_arn" {
  description = "The only image registry that the push role can use."
  type        = string
}

variable "state_bucket_arn" {
  description = "The bucket that stores Terraform's state. The plan role can only read it."
  type        = string
}

variable "create_oidc_provider" {
  description = "Set to false if your AWS account already trusts GitHub. An account can do this only once."
  type        = bool
  default     = true
}
