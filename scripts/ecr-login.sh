#!/usr/bin/env bash
# Gives the local cluster a login for the image registry. It lasts 12 hours.
# Run with: make ecr-login

set -euo pipefail

context="kind-secure-delivery"
deployment_file="platform/manifests/demo-app/deployment.yaml"

# The image address looks like this:
#   ACCOUNT.dkr.ecr.REGION.amazonaws.com/NAME@DIGEST
image=$(awk '$1 == "image:" { print $2; exit }' "$deployment_file")
registry="${image%%/*}"
region=$(echo "$registry" | cut -d. -f4)

password=$(aws ecr get-login-password --region "$region")

# The demo app downloads the image, and Kyverno reads its signature.
for namespace in demo kyverno; do
  kubectl create secret docker-registry ecr-pull \
    --namespace "$namespace" \
    --docker-server="$registry" \
    --docker-username=AWS \
    --docker-password="$password" \
    --dry-run=client --output yaml |
    kubectl --context "$context" apply --filename -
done

# Restart Kyverno so that it uses the new login.
kyverno="deployment/kyverno-admission-controller"
if kubectl --context "$context" get "$kyverno" --namespace kyverno >/dev/null 2>&1; then
  kubectl --context "$context" rollout restart "$kyverno" --namespace kyverno
  kubectl --context "$context" rollout status "$kyverno" --namespace kyverno --timeout=120s
fi

echo "The cluster can use ${registry} for the next 12 hours."
