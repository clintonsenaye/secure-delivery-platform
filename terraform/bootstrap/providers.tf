provider "aws" {
  region = var.aws_region

  # Add these tags to everything, so costs are easy to track.
  default_tags {
    tags = {
      Project     = var.project_name
      Environment = "shared"
      Owner       = var.owner
      ManagedBy   = "terraform"
    }
  }
}
