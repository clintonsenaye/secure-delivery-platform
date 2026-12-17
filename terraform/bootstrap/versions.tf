terraform {
  # Needed for state locking in S3.
  required_version = ">= 1.12"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # The state for this folder stays on your machine, because the bucket does not
  # exist yet.
}
