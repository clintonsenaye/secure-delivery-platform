# Evidence

Proof that the platform has been built and tested. Unfamiliar word? See
[Concepts](../docs/concepts.md).

## Captured

| File | Shows |
|---|---|
| [01](01-terraform-apply-complete.png) | 36 cloud resources created from code |
| [02](02-nodes-and-pods-running.png) | Two nodes running, with no public address |
| [03](03-ecr-immutable-tags.png) | Registry settings: tags cannot be reused, and new images are scanned |
| [04](04-eks-cluster-overview.png) | The cloud cluster running |
| [05](05-eks-api-endpoint-restricted.png) | Cluster access limited to one address |
| [06](06-terraform-destroy-complete.png) | All 36 resources deleted, so charges stopped |
| [07](07-signature-verified-independently.txt) | The running image's signature, checked separately from the pipeline |
| [08](08-signed-image-allowed.txt) | Kyverno allows our signed image, deployed by ArgoCD |
| [09](09-unsigned-image-refused.txt) | Kyverno refuses an unsigned image |
| [10](10-argocd-restores-deleted-app.txt) | ArgoCD restores the app after it is deleted |
| [11](11-other-signer-refused.txt) | Kyverno refuses an image signed by someone else |
| [12](12-full-pipeline-run.txt) | A full pipeline run: scanned, built, signed and checked |
| [13](13-bad-change-undone.txt) | A bad change reaches the app, and is undone through Git |

Files 01 to 06 were captured on 5 August 2026, 07 on 7 August 2026,
and 08 to 13 on 17 December 2026.

To repeat files 08 to 11 and 13 yourself, see [Demonstrations](../docs/demonstrations.md).

## What was hidden

Home internet address, account names, computer name, unrelated browser tabs and the
AWS account number were removed from the screenshots. The account number does appear
in files 07 to 09 and 12, because it is part of every image address and is already public in this
repository.
