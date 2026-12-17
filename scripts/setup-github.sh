#!/usr/bin/env bash
# Sets up the GitHub repository: the pipeline's variables, its permissions, and
# the rules that protect main. Safe to run again. Run with: make setup-github

set -euo pipefail

ci_output() {
  terraform -chdir=terraform/environments/ci output -raw "$1"
}

repository=$(ci_output github_repository)

set_variable() {
  gh variable set "$1" --repo "$repository" --body "$2"
}

echo "Setting the pipeline's variables. None of them is a secret."
set_variable AWS_ROLE_ARN "$(ci_output gha_push_role_arn)"
set_variable AWS_PLAN_ROLE_ARN "$(ci_output gha_plan_role_arn)"
set_variable AWS_REGION "$(ci_output aws_region)"
set_variable TF_OWNER "$(ci_output owner)"
set_variable TF_STATE_BUCKET "$(terraform -chdir=terraform/bootstrap output -raw state_bucket_name)"

echo "Letting the pipeline open pull requests"
gh api --method PUT "repos/${repository}/actions/permissions/workflow" \
  -f default_workflow_permissions=read \
  -F can_approve_pull_request_reviews=true

echo "Protecting the main branch"
existing_rules=$(gh api "repos/${repository}/rulesets" --jq '.[].name')
if grep -qx "protect-main" <<< "$existing_rules"; then
  echo "The rules already exist."
else
  gh api --method POST "repos/${repository}/rulesets" \
    --input .github/protect-main.json --silent
fi

scripts/check-github.sh
