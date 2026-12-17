#!/usr/bin/env bash
# Shows the values to copy into GitHub, and checks that GitHub, AWS and the
# policies agree. Run with: make ci-config

set -euo pipefail

ci_output() {
  terraform -chdir=terraform/environments/ci output -raw "$1"
}

repository=$(ci_output github_repository)

echo "Add these in GitHub, under Settings, Secrets and variables, Actions, Variables:"
echo
echo "  AWS_ROLE_ARN       $(ci_output gha_push_role_arn)"
echo "  AWS_PLAN_ROLE_ARN  $(ci_output gha_plan_role_arn)"
echo "  AWS_REGION         $(ci_output aws_region)"
echo "  TF_OWNER           $(ci_output owner)"
echo "  TF_STATE_BUCKET    $(terraform -chdir=terraform/bootstrap output -raw state_bucket_name)"
echo
echo "There are no secrets to add."

# AWS only accepts a token if these two values are the same.
echo
echo "The repository's identity. These two lines must match:"
echo "  AWS expects   $(ci_output repository_claim)"
echo "  GitHub sends  $(gh api "repos/${repository}" \
  --jq '"repo:\(.owner.login)@\(.owner.id)/\(.name)@\(.id)"')"

echo
echo "The signer in both files in policies/ must be:"
echo "  subject  $(ci_output cosign_certificate_identity)"
echo "  issuer   $(ci_output cosign_certificate_oidc_issuer)"
