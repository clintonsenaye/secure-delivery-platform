# Creates the S3 bucket that stores Terraform's records (its "state"). Run this
# once for each AWS account, before anything else.

data "aws_caller_identity" "current" {}

locals {
  # Bucket names must be unique across all of AWS, so add the account ID.
  bucket_name = "${var.project_name}-tfstate-${data.aws_caller_identity.current.account_id}-${var.aws_region}"
}

# One bucket for all environments. Each has its own folder.
resource "aws_s3_bucket" "state" {
  #checkov:skip=CKV_AWS_18:Access logs need a second bucket and cost money for every request.
  #checkov:skip=CKV_AWS_144:A copy in another region doubles the cost. Old versions are already kept.
  #checkov:skip=CKV2_AWS_62:Nothing needs to be told when a file changes.
  #checkov:skip=CKV2_AWS_61:The cleanup rules are in a separate block below.
  #checkov:skip=CKV_AWS_145:AWS already encrypts the files for free. Our own key would cost money for every request.
  bucket = local.bucket_name

  # Stop Terraform from deleting this bucket by mistake.
  lifecycle {
    prevent_destroy = true
  }
}

# Keep old versions, so a damaged file can be restored.
resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Encrypt the files.
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  #checkov:skip=CKV2_AWS_67:We do not use our own encryption key here.
  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled = true
  }
}

# Block all public access.
resource "aws_s3_bucket_public_access_block" "state" {
  bucket = aws_s3_bucket.state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Only allow encrypted connections.
resource "aws_s3_bucket_policy" "state" {
  bucket = aws_s3_bucket.state.id
  policy = data.aws_iam_policy_document.state.json

  # Block public access first.
  depends_on = [aws_s3_bucket_public_access_block.state]
}

data "aws_iam_policy_document" "state" {
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions   = ["s3:*"]
    resources = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

# Delete old versions after 90 days.
resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    id     = "expire-noncurrent-state-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    # Remove uploads that never finished.
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}
