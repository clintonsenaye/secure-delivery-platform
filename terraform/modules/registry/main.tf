# Creates the registry that stores our images.

resource "aws_ecr_repository" "app" {
  #checkov:skip=CKV_AWS_136:AWS already encrypts the images. Our own key would cost about $1 a month.
  name = var.repository_name

  # Image tags cannot be reused, so a tag always means the same image.
  image_tag_mutability = var.image_tag_mutability

  # Signing data uses tags that start with sha256-. They must be allowed to
  # change, or signing fails. Each one belongs to a single digest, so this is
  # safe.
  dynamic "image_tag_mutability_exclusion_filter" {
    for_each = var.changeable_tags

    content {
      filter      = image_tag_mutability_exclusion_filter.value
      filter_type = "WILDCARD"
    }
  }

  image_scanning_configuration {
    # Free scan of every new image
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  # If false, refuse to delete the registry while it still holds images.
  force_delete = var.force_delete

  tags = {
    Name = var.repository_name
  }
}

# Delete old images to save money. The first matching rule wins, so the order
# matters. Signatures have their own rule, so they are not counted as images.

locals {
  # Each image has up to three signature files.
  max_signatures = var.max_images * 3
}

resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images after 14 days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 14
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep the most recent ${local.max_signatures} cosign signature and attestation artefacts"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["sha256-"]
          countType     = "imageCountMoreThan"
          countNumber   = local.max_signatures
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 3
        description  = "Keep the most recent ${var.max_images} application images"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["sha-"]
          countType     = "imageCountMoreThan"
          countNumber   = var.max_images
        }
        action = { type = "expire" }
      },
      {
        # Must be last: limits anything the other rules did not match.
        rulePriority = 4
        description  = "Catch-all cap on anything not matched above"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = var.max_images + local.max_signatures
        }
        action = { type = "expire" }
      },
    ]
  })
}

# These were renamed. Tells Terraform to keep them, not delete and recreate them.

moved {
  from = aws_ecr_repository.this
  to   = aws_ecr_repository.app
}

moved {
  from = aws_ecr_lifecycle_policy.this
  to   = aws_ecr_lifecycle_policy.app
}
