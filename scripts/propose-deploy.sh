#!/usr/bin/env bash
# Opens a pull request that updates the demo app to a newly signed image.
#
# The build-sign-attest workflow runs this. It needs four environment variables:
#   IMAGE     the image name, without a tag
#   DIGEST    the image digest, starting with sha256:
#   TAG       the image tag, used in the title
#   GH_TOKEN  lets the script open the pull request

set -euo pipefail

deployment_file="platform/manifests/demo-app/deployment.yaml"
deploy_branch="deploy/demo-app"
title="deploy: demo-app ${TAG}"

# Always deploy by digest, so the image that runs is the one that was signed.
if [[ ! "$DIGEST" =~ ^sha256:[0-9a-f]{64}$ ]]; then
  echo "::error::DIGEST is not valid: '${DIGEST}'"
  exit 1
fi

# Update the image, and the two values the app shows at /version.
export IMAGE_REFERENCE="${IMAGE}@${DIGEST}"
yq -i '
  .spec.template.spec.containers[0].image = strenv(IMAGE_REFERENCE) |
  (.spec.template.spec.containers[0].env[] | select(.name == "IMAGE_REF") | .value) = strenv(IMAGE_REFERENCE) |
  (.spec.template.spec.containers[0].env[] | select(.name == "IMAGE_DIGEST") | .value) = strenv(DIGEST)
' "$deployment_file"

if git diff --quiet -- "$deployment_file"; then
  echo "The demo app already uses this image. Nothing to do."
  exit 0
fi

# Only this script uses the deploy branch, so it is safe to replace it.
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git switch --create "$deploy_branch"
git add "$deployment_file"
git commit --message "$title"
git push --force origin "$deploy_branch"

description="Updates the demo app to a new image. The pipeline has scanned, signed and checked it.

- Image: \`${IMAGE_REFERENCE}\`
- Built from: ${GITHUB_SHA}
- Pipeline run: ${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}

**To deploy:** approve the waiting check, then merge. ArgoCD does the rest."

# Update the open pull request, or create one if there is none.
pull_request_url=$(gh pr list --head "$deploy_branch" --state open --json url --jq '.[0].url // empty')

if [[ -n "$pull_request_url" ]]; then
  gh pr edit "$pull_request_url" --title "$title" --body "$description"
else
  pull_request_url=$(gh pr create --base main --head "$deploy_branch" --title "$title" --body "$description")
fi

echo "::notice title=Approve the check, then merge::${pull_request_url}"
echo "To deploy, approve the waiting check and merge: ${pull_request_url}" >> "$GITHUB_STEP_SUMMARY"
