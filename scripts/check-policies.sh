#!/usr/bin/env bash
# Checks that every policy in policies/ is in the local cluster and ready.
# If a policy is missing, images run unchecked, yet everything looks healthy.
# Run with: make check-policies

set -euo pipefail

context="kind-secure-delivery"
all_ready=true

for policy_file in policies/*.yaml; do
  # Each file has the same name as the policy inside it.
  policy_name=$(basename "$policy_file" .yaml)

  ready=$(kubectl --context "$context" get clusterpolicy "$policy_name" \
    --output jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)

  if [[ "$ready" == "True" ]]; then
    echo "ready      ${policy_name}"
  else
    echo "NOT READY  ${policy_name}"
    all_ready=false
  fi
done

if [[ "$all_ready" == false ]]; then
  echo
  echo "The guard is NOT fully in place, so images may run unchecked."
  echo "To see why, run: kubectl --context ${context} describe application kyverno-policies -n argocd"
  exit 1
fi

echo "The guard is in place."
