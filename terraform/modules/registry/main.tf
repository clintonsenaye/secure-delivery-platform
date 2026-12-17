# Creates the registry that stores our images.

resource "aws_ecr_repository" "app" {
  #checkov:skip=CKV_AWS_136:AWS already encrypts the images. Our own key would cost about $1 a month.
  name = var.repository_name

  # Image tags cannot be reused, so a tag always means the same image.
  image_tag_mutability = "IMMUTABLE"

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

# Delete old images to save money. Signatures have no tag of their own. They are
# attached to an image, and AWS deletes them together with it.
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
        description  = "Keep the most recent ${var.max_images} application images"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["sha-"]
          countType     = "imageCountMoreThan"
          countNumber   = var.max_images
        }
        action = { type = "expire" }
      },
    ]
  })
}
