terraform {
  # Same bucket as dev, different folder.
  backend "s3" {
    key          = "env/prod/terraform.tfstate"
    use_lockfile = true
    encrypt      = true
  }
}
