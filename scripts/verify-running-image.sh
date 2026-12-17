#!/usr/bin/env bash
# Checks that our pipeline signed the image the demo app is running.
# Run with: make verify-running-image

set -euo pipefail

context="kind-secure-delivery"
policy_file="policies/require-signed-images.yaml"

image=$(kubectl --context "$context" get deployment demo-app --namespace demo \
  --output jsonpath='{.spec.template.spec.containers[0].image}')

if [[ "$image" != *@sha256:* ]]; then
  echo "The image is not referenced by digest: ${image}"
  exit 1
fi

# Expect the same signer as the policy does.
signer=$(sed -n 's/.*subject: "\(https.*\)"/\1/p' "$policy_file")
issuer=$(sed -n 's/.*issuer: "\(https.*\)"/\1/p' "$policy_file")

echo "Image:  ${image}"
echo "Signer: ${signer}"

cosign verify "$image" \
  --certificate-identity "$signer" \
  --certificate-oidc-issuer "$issuer" > /dev/null

echo "The signature is valid."
