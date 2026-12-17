# Security

What this project protects, what it does not, and what is still unfinished.
Unfamiliar word? See [Concepts](concepts.md).

## Attacks and answers

| If an attacker... | What stops them |
|---|---|
| Runs an unsigned image | Kyverno refuses it |
| Signs an image with their own identity | Kyverno refuses it: wrong signer |
| Moves a tag to a bad image | The registry refuses, and we run by digest anyway |
| Changes the running app directly | ArgoCD puts it back |
| Searches the pipeline for passwords | None are stored there |
| Uses a pull request to reach the cloud | It only ever gets read-only access |

## Layers

No single control is trusted alone. Each layer can catch what another misses.

```mermaid
flowchart LR
    A["Pull request<br/>required"] --> B["Scans"] --> C["Short-lived<br/>access"] --> D["Signature and<br/>provenance"] --> E["Locked<br/>tags"] --> F["Guard at<br/>the door"] --> G["Few rights<br/>while running"]
```

## Credentials

A **credential** is anything that proves who you are, such as a password, key or
token. This is the full list:

| Credential | Held by | Lasts |
|---|---|---|
| GitHub identity token | The pipeline | Minutes |
| AWS access | The pipeline | Up to 1 hour |
| GitHub job token | The pipeline | One run |
| ArgoCD's cluster token | ArgoCD | Short, renewed automatically |
| Local cluster access file | You | Until you delete the cluster |
| ArgoCD admin password | You | Until you change it |
| Registry download token | The local cluster | 12 hours |

Your own AWS login is needed for setup and is not stored in the project. The last
row exists only because the local cluster has no AWS identity. A cluster in AWS
would not need it.

## What it does not protect against

**A signature proves origin, not quality.** Our pipeline will happily sign bad code
if someone merges bad code.

```mermaid
flowchart LR
    A["Bad code is merged"] --> B["Pipeline builds<br/>and signs it"] --> C["Guard sees<br/>a valid seal"] --> D["It runs"]
    classDef bad fill:#fbe6e3,stroke:#c0392b,color:#5b1a12
    class A,D bad
```

Other limits:

- **Only new pods are checked.** Nothing re-checks a pod that is already running.
- **Only the `demo` namespace is guarded.** Others are not.
- **A cluster administrator can switch the guard off.**
- **Deleting a policy file removes that rule.** Pull requests make this visible, not impossible.
- **Scans go out of date.** An image that is clean today may have a known weakness tomorrow.
- **We depend on Sigstore.** If it is down, new pods may not start.
- **The AWS account number is public,** because it is part of every image address. It is not a secret.

## Still to do

| Gap | Why it matters |
|---|---|
| Merging needs a pull request and a passing scan, but no approval from a second person | One person can approve their own change |
| Base images, the starting layers of our image, use tags, not digests | We do not yet follow our own rule there |
| ArgoCD can change anything in the cluster | It should be limited to what it needs |
| Kubernetes Secrets in `dev` have no encryption key of our own | Supported in code, but turned off to save cost |
| Nobody watches the Rekor logbook | A fake signature could go unseen |

## Checking our own setup

**Checkov** and **Trivy** scan the Terraform files for unsafe settings. When we
accept a finding, we write down the reason: beside the code for Checkov, and in
[.trivyignore.yaml](../.trivyignore.yaml) for Trivy.

Next: [why it was built this way](decisions.md).
