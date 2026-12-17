# Lets GitHub Actions use AWS without a stored key. GitHub proves which
# repository and branch is asking, and AWS gives it short-lived access. See
# docs/pipeline.md.

locals {
  oidc_issuer_host = "token.actions.githubusercontent.com"
  oidc_issuer_url  = "https://token.actions.githubusercontent.com"

  # The provider we created, or the one that already existed
  oidc_provider_arn = var.create_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : data.aws_iam_openid_connect_provider.existing[0].arn

  # Split "owner/name" into two parts.
  github_owner           = split("/", var.github_repository)[0]
  github_repository_name = split("/", var.github_repository)[1]

  # How GitHub names this repository: names plus permanent IDs. Example:
  # repo:clintonsenaye@57267374/secure-delivery-platform@1323617369
  repository_claim = "repo:${local.github_owner}@${var.github_owner_id}/${local.github_repository_name}@${var.github_repository_id}"

  # What GitHub sends for the main branch, and for a pull request
  main_branch_claim  = "${local.repository_claim}:ref:refs/heads/main"
  pull_request_claim = "${local.repository_claim}:pull_request"
}

# Tell AWS to trust GitHub.

resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_oidc_provider ? 1 : 0

  url = local.oidc_issuer_url

  # Only accept tokens made for AWS.
  client_id_list = ["sts.amazonaws.com"]

  tags = {
    Name = "${var.name_prefix}-github-actions"
  }
}

# An AWS account can have only one of these, so use the existing one.
data "aws_iam_openid_connect_provider" "existing" {
  count = var.create_oidc_provider ? 0 : 1

  url = local.oidc_issuer_url
}

# Role 1: push images

data "aws_iam_policy_document" "push_assume" {
  statement {
    sid    = "GitHubActionsPushRole"
    effect = "Allow"

    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }

    # Only accept tokens made for AWS.
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_issuer_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Important: only the main branch of our repository can use this role. Keep
    # StringEquals and the full value. A wildcard could let other repositories
    # in.
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_issuer_host}:sub"
      values   = [local.main_branch_claim]
    }
  }
}

resource "aws_iam_role" "push" {
  name        = "${var.name_prefix}-gha-ecr-push"
  description = "Assumed by GitHub Actions on ${var.github_repository} to push signed images to ECR. No stored access key exists."

  assume_role_policy = data.aws_iam_policy_document.push_assume.json

  tags = {
    Name = "${var.name_prefix}-gha-ecr-push"
  }
}

data "aws_iam_policy_document" "push" {
  # Logging in to the registry. AWS does not allow this to be limited to one
  # registry.
  statement {
    sid       = "EcrAuth"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  # Everything else is limited to our registry.
  statement {
    sid    = "EcrPushAndRead"
    effect = "Allow"

    actions = [
      # Push images
      "ecr:BatchCheckLayerAvailability",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
      # Read them back, to check the signature
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
      "ecr:DescribeImages",
      "ecr:ListImages",
      "ecr:DescribeRepositories",
      # Find signatures stored beside an image
      "ecr:GetRegistryPolicy",
    ]

    resources = [var.ecr_repository_arn]
  }
}

resource "aws_iam_policy" "push" {
  name        = "${var.name_prefix}-gha-ecr-push"
  description = "Push and read access to named ECR repositories. Deliberately grants nothing else: no EKS, no S3, no IAM."
  policy      = data.aws_iam_policy_document.push.json
}

resource "aws_iam_role_policy_attachment" "push" {
  role       = aws_iam_role.push.name
  policy_arn = aws_iam_policy.push.arn
}

# Role 2: read only, for pull requests. It is separate so that unreviewed code
# can never push an image.

data "aws_iam_policy_document" "plan_assume" {
  statement {
    sid     = "GitHubActionsPlanRole"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_issuer_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Only pull requests and the main branch of our repository can use it.
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_issuer_host}:sub"
      values   = [local.pull_request_claim, local.main_branch_claim]
    }
  }
}

resource "aws_iam_role" "plan" {
  name        = "${var.name_prefix}-gha-terraform-plan"
  description = "Assumed by GitHub Actions on ${var.github_repository} to run `terraform plan` on pull requests. Read only."

  assume_role_policy = data.aws_iam_policy_document.plan_assume.json

  tags = {
    Name = "${var.name_prefix}-gha-terraform-plan"
  }
}

data "aws_iam_policy_document" "plan" {
  #checkov:skip=CKV_AWS_356:AWS does not allow most of these read actions to be limited to one resource.
  # Read access to only the services this project uses
  statement {
    sid    = "DescribeInfrastructure"
    effect = "Allow"

    # Do not add ec2:Get*. It would also allow reading Windows passwords.
    actions = [
      "autoscaling:Describe*",
      "ec2:Describe*",
      "ecr:Describe*",
      "ecr:List*",
      "ecr:GetLifecyclePolicy",
      "ecr:GetRepositoryPolicy",
      "eks:Describe*",
      "eks:List*",
      "elasticloadbalancing:Describe*",
      "kms:Describe*",
      "kms:GetKeyPolicy",
      "kms:GetKeyRotationStatus",
      "kms:List*",
      "logs:Describe*",
      "logs:ListTagsForResource",
      "tag:GetResources",
    ]

    resources = ["*"]
  }

  # Terraform needs to read roles and policies to compare them.
  statement {
    sid    = "ReadIamForRefresh"
    effect = "Allow"

    actions = [
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:GetPolicy",
      "iam:GetPolicyVersion",
      "iam:GetOpenIDConnectProvider",
      "iam:ListRolePolicies",
      "iam:ListAttachedRolePolicies",
      "iam:ListPolicyVersions",
      "iam:ListOpenIDConnectProviders",
      "iam:ListInstanceProfilesForRole",
    ]

    resources = ["*"]
  }

  # Read Terraform's state. This role cannot write, so the plan runs with
  # -lock=false.
  statement {
    sid       = "ReadTerraformState"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:GetObjectVersion"]
    resources = ["${var.state_bucket_arn}/env/*"]
  }

  statement {
    sid       = "ListTerraformStateBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket", "s3:GetBucketLocation"]
    resources = [var.state_bucket_arn]
  }
}

resource "aws_iam_policy" "plan" {
  #checkov:skip=CKV_AWS_355:AWS does not allow most of these read actions to be limited to one resource.
  name        = "${var.name_prefix}-gha-terraform-plan"
  description = "Read only access sufficient for `terraform plan`. No write action of any kind, including no ability to acquire the state lock."
  policy      = data.aws_iam_policy_document.plan.json
}

resource "aws_iam_role_policy_attachment" "plan" {
  role       = aws_iam_role.plan.name
  policy_arn = aws_iam_policy.plan.arn
}
