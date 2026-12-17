#!/usr/bin/env bash
# Creates the Terraform settings files that stay on your machine and out of Git.
# It never changes a file that already exists. `make setup` runs this.

set -euo pipefail

# shellcheck source=settings.env
source settings.env

# Saves its input to a file, unless the file already exists.
create_file() {
  if [[ -f "$1" ]]; then
    echo "kept     $1"
  else
    cat > "$1"
    echo "created  $1"
  fi
}

# Use the name exactly as GitHub writes it, because signatures depend on it.
name_on_github=$(gh api "repos/${GITHUB_REPOSITORY}" --jq .full_name)
if [[ "$name_on_github" != "$GITHUB_REPOSITORY" ]]; then
  echo "GitHub calls this repository ${name_on_github}. Change settings.env to match."
  exit 1
fi

owner_id=$(gh api "repos/${GITHUB_REPOSITORY}" --jq .owner.id)
repository_id=$(gh api "repos/${GITHUB_REPOSITORY}" --jq .id)
account_id=$(aws sts get-caller-identity --query Account --output text)
my_address=$(curl --fail --silent --show-error https://checkip.amazonaws.com)

# Must match bucket_name in terraform/bootstrap/main.tf.
state_bucket="secure-delivery-tfstate-${account_id}-${AWS_REGION}"

create_file terraform/bootstrap/terraform.tfvars <<EOF
aws_region = "${AWS_REGION}"
owner      = "${RESOURCE_OWNER}"
EOF

create_file terraform/environments/ci/terraform.tfvars <<EOF
aws_region           = "${AWS_REGION}"
owner                = "${RESOURCE_OWNER}"
github_repository    = "${GITHUB_REPOSITORY}"
github_owner_id      = "${owner_id}"
github_repository_id = "${repository_id}"
state_bucket_arn     = "arn:aws:s3:::${state_bucket}"
EOF

for environment in dev prod; do
  create_file "terraform/environments/${environment}/terraform.tfvars" <<EOF
aws_region = "${AWS_REGION}"
owner      = "${RESOURCE_OWNER}"

# Only this internet address can reach the cluster. Update it if yours changes.
public_access_cidrs = ["${my_address}/32"]
EOF
done

# Tells each environment where Terraform keeps its records.
for environment in ci dev prod; do
  create_file "terraform/environments/${environment}/backend.hcl" <<EOF
bucket       = "${state_bucket}"
region       = "${AWS_REGION}"
encrypt      = true
use_lockfile = true
EOF
done
