#!/usr/bin/env bash
# Installs ArgoCD on the local cluster. ArgoCD then installs everything else
# from Git. Run with: make argocd-up

set -euo pipefail

context="kind-secure-delivery"
argocd_chart_version="10.2.3"

echo "Installing ArgoCD"
helm upgrade --install argocd argo-cd \
  --repo https://argoproj.github.io/argo-helm \
  --version "$argocd_chart_version" \
  --namespace argocd --create-namespace \
  --values platform/argocd/values.yaml \
  --kube-context "$context" \
  --wait --timeout 10m --hide-notes

echo "Telling ArgoCD where to find the apps"
kubectl --context "$context" apply --filename platform/bootstrap/root-app.yaml

echo "Waiting for Kyverno"
kubectl --context "$context" wait --for=create namespace/kyverno --timeout=300s

# The demo app starts last, so create its namespace now to hold the login.
kubectl --context "$context" apply --filename platform/manifests/demo-app/namespace.yaml
scripts/ecr-login.sh || echo "Login failed. Sign in to AWS, then run: make ecr-login"

echo "Waiting for the policies"
kubectl --context "$context" wait --for=create crd/clusterpolicies.kyverno.io --timeout=300s
for policy_file in policies/*.yaml; do
  policy="clusterpolicy/$(basename "$policy_file" .yaml)"
  kubectl --context "$context" wait --for=create "$policy" --timeout=180s
  kubectl --context "$context" wait --for=condition=Ready "$policy" --timeout=180s
done

scripts/check-policies.sh

echo "ArgoCD is ready. The demo app starts in a minute or two."
echo "To watch it, run: make argocd-status"
