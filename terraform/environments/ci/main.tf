# The AWS parts the pipeline needs: an image registry and an identity for
# GitHub. Costs about $0.01 a month. Leave it running, because your cluster uses
# these images.

locals {
  environment = "ci"
  name_prefix = "${var.project_name}-${local.environment}"
}

# The image registry

module "registry" {
  source = "../../modules/registry"

  repository_name = "${local.name_prefix}/app"

  # Image tags cannot be reused. Only signing data (sha256-*) can change.
  image_tag_mutability = "IMMUTABLE_WITH_EXCLUSION"
  changeable_tags      = ["sha256-*"]

  max_images = 30

  # Refuse to delete the registry while it still holds images.
  force_delete = false
}

# Lets GitHub Actions use AWS without a stored key.

module "github_oidc" {
  source = "../../modules/github_oidc"

  name_prefix          = local.name_prefix
  create_oidc_provider = var.create_github_oidc_provider

  # Only the main branch of this repository can push images. The ID numbers are
  # permanent. Names can be taken by someone else, IDs cannot.
  github_repository    = var.github_repository
  github_owner_id      = var.github_owner_id
  github_repository_id = var.github_repository_id

  # Only this registry can be used.
  ecr_repository_arn = module.registry.repository_arn

  # Pull requests can read the state, to preview changes.
  state_bucket_arn = var.state_bucket_arn
}
