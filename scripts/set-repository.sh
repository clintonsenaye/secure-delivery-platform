#!/usr/bin/env bash
# Writes the repository name from settings.env into every file that needs it.
# These files cannot read settings themselves. `make setup` runs this.

set -euo pipefail

# shellcheck source=settings.env
source settings.env

files=(
  app/src/Dockerfile
  platform/apps/demo-app/application.yaml
  platform/apps/kyverno-policies/application.yaml
  platform/bootstrap/root-app.yaml
  policies/require-provenance.yaml
  policies/require-signed-images.yaml
)

if [[ ! "$GITHUB_REPOSITORY" =~ ^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$ ]]; then
  echo "GITHUB_REPOSITORY in settings.env must look like owner/name."
  exit 1
fi

# Replace the owner and name in addresses such as https://github.com/owner/name,
# and keep whatever comes after: ".git", "/.github" or a closing quote.
for file in "${files[@]}"; do
  sed -i.bak -E \
    "s#https://github\.com/[^/\"]+/[^/\"]+(\.git\$|/\.github|\")#https://github.com/${GITHUB_REPOSITORY}\1#" \
    "$file"
  rm "$file.bak"

  if ! grep -qF "https://github.com/${GITHUB_REPOSITORY}" "$file"; then
    echo "Could not set the repository in ${file}."
    exit 1
  fi
done

echo "The project files use ${GITHUB_REPOSITORY}."
