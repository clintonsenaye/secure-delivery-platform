# Demonstrations

Three short demos on the free local cluster. Complete [Setup](setup.md) first.
Unfamiliar word? See [Concepts](concepts.md).

| Demo | Shows | Time |
|---|---|---|
| [1. Self-healing](#demo-1-self-healing) | The cluster repairs unapproved changes | 3 min |
| [2. Undo](#demo-2-undo) | A bad change reversed using Git alone | 10 min |
| [3. The wrong seal](#demo-3-the-wrong-seal) | The guard refuses unsigned images and images signed by someone else | 5 min |

Before you start:

```bash
make ecr-login
make check-policies
make argocd-status    # everything Synced and Healthy
alias k='kubectl --context kind-secure-delivery'
```

Leave this running in a second window, so people can watch the cluster react:

```bash
watch -n1 'kubectl --context kind-secure-delivery get deploy,pods -n demo'
```

## Demo 1: Self-healing

```mermaid
flowchart LR
    A["Delete the app"] --> B["ArgoCD sees<br/>it is missing"] --> C["ArgoCD<br/>restores it"]
```

**Delete the Deployment, not a pod.** Kubernetes replaces a lost pod by itself, so that
would prove nothing. Only ArgoCD can bring back a whole Deployment.

```bash
k delete deployment demo-app -n demo
```

It returns within seconds, with new pod names. Now change something small:

```bash
k scale deployment demo-app -n demo --replicas=5
```

ArgoCD returns it to two.

> **Say:** a change nobody wrote down does not survive here.

## Demo 2: Undo

```mermaid
flowchart LR
    A["Good version"] --> B["Bad version<br/>merged"] --> C["Undo<br/>merged"] --> D["Good again,<br/>with full history"]
    classDef bad fill:#fbe6e3,stroke:#c0392b,color:#5b1a12
    class B bad
```

Run `make demo-ui` in a third window. Then:

1. Create a branch and change the value of `GREETING` in
   `platform/manifests/demo-app/deployment.yaml` to `BROKEN`.
2. Open a pull request and choose **Squash and merge**.
3. Wait. Do not run any deploy command. Within about a minute the cluster updates.
4. Refresh http://localhost:8082. If it stops responding, run `make demo-ui` again,
   because the old pod has gone.
5. Undo it:

```bash
git switch main && git pull
git switch -c undo-greeting
git revert --no-edit HEAD
git push -u origin undo-greeting
gh pr create --fill
```

Merge that pull request, and the old greeting returns.

> **Say:** the mistake and the fix are both on record, with names and times.

## Demo 3: The wrong seal

This is the demo that proves the main claim.

```mermaid
flowchart TD
    A["Image with<br/>no signature"] --> G{"Guard: did our<br/>pipeline sign it?"}
    B["Image signed by<br/>the ArgoCD project"] --> G
    C["Image signed by<br/>our pipeline"] --> G
    G -->|no| X["Refused"]
    G -->|yes| Y["Runs"]
    classDef good fill:#e3f3ea,stroke:#2e8b57,color:#12492b
    classDef bad fill:#fbe6e3,stroke:#c0392b,color:#5b1a12
    class Y good
    class X bad
```

**First, show our image running.** Otherwise the guard might just be refusing
everything.

```bash
k get pods -n demo
```

**Write a test file.** It asks only for safe permissions, so the signature is the only
thing left to fail.

```bash
cat > /tmp/test-pod.yaml <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: guard-test
  namespace: demo
spec:
  automountServiceAccountToken: false
  securityContext:
    runAsNonRoot: true
    runAsUser: 65532
    seccompProfile: {type: RuntimeDefault}
  containers:
    - name: app
      image: TEST_IMAGE
      securityContext:
        allowPrivilegeEscalation: false
        capabilities: {drop: [ALL]}
YAML
```

**Try an image with no signature.** BusyBox is a small public image.

```bash
UNSIGNED=docker.io/library/busybox@sha256:5b0da975d434fb4475a57a353c505122dffbe8b066b7414a3a4391e20bc41028
sed "s|TEST_IMAGE|$UNSIGNED|" /tmp/test-pod.yaml | k apply -f -
```

It is refused.

**Try an image signed by someone else.** This is ArgoCD's own image. First, confirm
that its signature is real:

```bash
OTHER=quay.io/argoproj/argocd@sha256:c298cedbaeb31532ba8d4e9904eba9e4987e067293fbd86400c5194e78f743d5
cosign verify "$OTHER" \
  --certificate-identity https://github.com/argoproj/argo-cd/.github/workflows/image-reuse.yaml@refs/tags/v3.5.0 \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com > /dev/null
```

Now try to run it:

```bash
sed "s|TEST_IMAGE|$OTHER|" /tmp/test-pod.yaml | k apply -f -
```

The signature is real, and the image is still refused.

> **Say:** the guard does not ask "is it signed?" It asks "did *our pipeline* sign it?"

Both tries show the same message, `no matching signatures found`. To Kyverno, a
signature from the wrong signer does not count. For proof that it can read ArgoCD's
signature, see [file 11](../evidence/11-other-signer-refused.txt).

Nothing to clean up in the cluster: neither pod was created.

## Saving evidence

Save results in `evidence/`, numbered from 14, and list them in
[its README](../evidence/README.md). Before sharing a screenshot, check it for tokens,
email addresses, your home internet address and unrelated browser tabs.
