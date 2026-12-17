# Creates the S3 bucket that stores Terraform's records (its "state"). Run this
# once for each AWS account, before anything else.

data "aws_caller_identity" "current" {}

locals {
  # Bucket names must be unique across all of AWS, so add the account ID.
  bucket_name = "${var.project_name}-tfstate-${data.aws_caller_identity.current.account_id}-${var.aws_region}"
}

# One bucket for all environments. Each has its own folder.
resource "aws_s3_bucket" "state" {
  #checkov:skip=CKV_AWS_18:Server access logging needs a second bucket and bills per request. Out of scope for a portfolio project; CloudTrail data events would be the production answer.
  #checkov:skip=CKV_AWS_144:Cross-region replication doubles storage cost and is disproportionate for a single-account portfolio project. Versioning already covers accidental deletion.
  #checkov:skip=CKV2_AWS_62:S3 event notifications are not needed; nothing consumes state change events yet.
  #checkov:skip=CKV2_AWS_61:Lifecycle configuration is defined below in a separate resource, which Checkov does not always associate.
  #checkov:skip=CKV_AWS_145:SSE-S3 (AES256) is used rather than SSE-KMS, deliberately. KMS would add per request charges on every state read and write and buys key rotation plus cross account access, neither of which a single account portfolio project needs. The bucket policy below already denies any non TLS request.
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
  #checkov:skip=CKV2_AWS_67:Customer managed KMS key rotation is not applicable; this bucket uses SSE-S3 by deliberate cost decision, documented in .trivyignore.yaml.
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
