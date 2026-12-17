# The AWS parts the pipeline needs: an image registry and an identity for
# GitHub. Costs about $0.01 a month. Leave it running, because your cluster uses
# these images.

locals {
  name_prefix = "${var.project_name}-${var.environment}"
}

# The image registry

module "registry" {
  source = "../../modules/registry"

  repository_name = "${local.name_prefix}/app"

  # Image tags cannot be reused. Only signing data (sha256-*) can change.
  image_tag_mutability = "IMMUTABLE_WITH_EXCLUSION"
  image_tag_mutability_exclusion_filters = [
    "sha256-*", # cosign .sig and .att artefacts
  ]

  scan_on_push = true

  # How many images and signatures to keep. They are counted separately.
  app_tag_prefixes        = ["sha-"]
  max_tagged_images       = var.max_tagged_images
  signature_tag_prefixes  = ["sha256-"]
  max_signature_artefacts = var.max_tagged_images * 3
  untagged_expiry_days    = 14

  # Refuse to delete the registry while it still holds images.
  force_delete = false
}

# Lets GitHub Actions use AWS without a stored key.

module "github_oidc" {
  source = "../../modules/github_oidc"

  name_prefix          = local.name_prefix
  github_repository    = var.github_repository
  create_oidc_provider = var.create_github_oidc_provider

  # Permanent ID numbers. Names can be taken by someone else, IDs cannot.
  github_owner_id      = var.github_owner_id
  github_repository_id = var.github_repository_id

  # Only these branches can push images.
  push_allowed_refs = var.github_push_refs

  # Only this registry can be used.
  ecr_repository_arns = [module.registry.repository_arn]

  # A second, read-only identity for pull requests
  create_plan_role   = var.create_plan_role
  state_bucket_arn   = var.state_bucket_arn
  state_key_prefixes = ["env/"]
}
