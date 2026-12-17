#!/usr/bin/env bash
# Checks that GitHub, AWS and the policies agree on who we are. If they do not,
# the pipeline cannot reach AWS, or the guard refuses our own images.
# Run with: make check-github

set -euo pipefail

ci_output() {
  terraform -chdir=terraform/environments/ci output -raw "$1"
}

repository=$(ci_output github_repository)
signer=$(ci_output cosign_certificate_identity)
all_match=true

# AWS only lets the pipeline in if these two values are the same.
aws_expects=$(ci_output repository_claim)
github_sends=$(gh api "repos/${repository}/actions/oidc/customization/sub" --jq .sub_claim_prefix)

if [[ "$aws_expects" == "$github_sends" ]]; then
  echo "match      AWS and GitHub"
else
  echo "DIFFERENT  AWS and GitHub"
  echo "           AWS expects:  ${aws_expects}"
  echo "           GitHub sends: ${github_sends}"
  all_match=false
fi

for policy_file in policies/*.yaml; do
  if grep -qF "subject: \"${signer}\"" "$policy_file"; then
    echo "match      ${policy_file}"
  else
    echo "DIFFERENT  ${policy_file}"
    echo "           The subject must be: ${signer}"
    all_match=false
  fi
done

if [[ "$all_match" == false ]]; then
  echo "Check settings.env and terraform/environments/ci/terraform.tfvars."
  exit 1
fi
