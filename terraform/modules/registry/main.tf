# Creates the registry that stores our images.

resource "aws_ecr_repository" "this" {
  #checkov:skip=CKV_AWS_136:AES256 (SSE-S3 equivalent) is used rather than KMS, deliberately. KMS adds about $1/month plus per request charges and buys key rotation and cross account grants, neither of which this single account project needs. encryption_type is a variable, so switching is a value change.
  name = var.repository_name

  # Image tags cannot be reused, so a tag always means the same image.
  image_tag_mutability = var.image_tag_mutability

  # Signing data uses tags that start with sha256-. They must be allowed to
  # change, or signing fails. Each one belongs to a single digest, so this is
  # safe.
  dynamic "image_tag_mutability_exclusion_filter" {
    for_each = var.image_tag_mutability_exclusion_filters

    content {
      filter      = image_tag_mutability_exclusion_filter.value
      filter_type = "WILDCARD"
    }
  }

  image_scanning_configuration {
    # Free scan of every new image
    scan_on_push = var.scan_on_push
  }

  encryption_configuration {
    encryption_type = var.encryption_type
    kms_key         = var.encryption_type == "KMS" ? var.kms_key_arn : null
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
  # Build the list first, then number the rules below.
  lifecycle_rules_ordered = concat(
    [
      {
        description = "Expire untagged images after ${var.untagged_expiry_days} days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = var.untagged_expiry_days
        }
      },
    ],

    length(var.signature_tag_prefixes) == 0 ? [] : [
      {
        description = "Keep the most recent ${var.max_signature_artefacts} cosign signature and attestation artefacts"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = var.signature_tag_prefixes
          countType     = "imageCountMoreThan"
          countNumber   = var.max_signature_artefacts
        }
      },
    ],

    length(var.app_tag_prefixes) == 0 ? [] : [
      {
        description = "Keep the most recent ${var.max_tagged_images} application images"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = var.app_tag_prefixes
          countType     = "imageCountMoreThan"
          countNumber   = var.max_tagged_images
        }
      },
    ],

    # Must be last: limits anything the other rules did not match.
    [
      {
        description = "Catch-all cap on anything not matched above"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = var.max_tagged_images + var.max_signature_artefacts
        }
      },
    ],
  )
}

resource "aws_ecr_lifecycle_policy" "this" {
  repository = aws_ecr_repository.this.name

  policy = jsonencode({
    rules = [
      for i, r in local.lifecycle_rules_ordered : {
        rulePriority = i + 1
        description  = r.description
        selection    = r.selection
        action       = { type = "expire" }
      }
    ]
  })
}

# Optional: let other AWS accounts download images. They can never push.

data "aws_iam_policy_document" "pull" {
  count = length(var.pull_principal_arns) > 0 ? 1 : 0

  statement {
    sid    = "AllowPull"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = var.pull_principal_arns
    }

    actions = [
      "ecr:GetDownloadUrlForLayer",
      "ecr:BatchGetImage",
      "ecr:BatchCheckLayerAvailability",
    ]
  }
}

resource "aws_ecr_repository_policy" "this" {
  count = length(var.pull_principal_arns) > 0 ? 1 : 0

  repository = aws_ecr_repository.this.name
  policy     = data.aws_iam_policy_document.pull[0].json
}
