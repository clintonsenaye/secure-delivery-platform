terraform {
  # The bucket name contains your account ID, so it is kept in backend.hcl,
  # which is not in Git.
  backend "s3" {
    key = "env/dev/terraform.tfstate"

    # Stops two people changing things at the same time.
    use_lockfile = true

    encrypt = true
  }
}
