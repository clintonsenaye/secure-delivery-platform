# Pipeline

This guide follows one change from a developer's keyboard to running software.
Unfamiliar word? See [Concepts](concepts.md).

## The journey

```mermaid
sequenceDiagram
    actor D as Developer
    participant G as GitHub
    participant P as Pipeline
    participant R as Registry
    participant A as ArgoCD
    participant K as Kyverno
    D->>G: Open a pull request
    G->>P: Scan it
    P-->>G: Scan passed
    D->>G: Merge
    G->>P: Build from main
    P->>R: Store image, signature and provenance
    P->>G: Open a pull request with the new digest
    D->>G: Review and merge
    A->>G: Anything new? (about every 30 seconds)
    A->>K: Please run this digest
    K->>R: Fetch signature and provenance
    K-->>A: Verified, go ahead
```

There are two merges. The first approves the **code**. The second approves
**running it**.

## Three jobs, three sets of permissions

Each job gets only the access it needs.

```mermaid
flowchart LR
    subgraph J1["Job 1: gate"]
        A["Look for leaked passwords"] --> B["Look for known weaknesses"]
    end
    subgraph J2["Job 2: build"]
        C["Build"] --> D["Scan"] --> E["Sign and attest"] --> F["Verify our own work"]
    end
    subgraph J3["Job 3: deploy"]
        H["Open a pull request"]
    end
    J1 -->|"on main only"| J2 --> J3
```

| Job | Can do | Cannot do |
|---|---|---|
| gate | Read the code | Touch the cloud |
| build | Add images to one registry, and sign | Change the code |
| deploy | Propose a change | Merge it, or reach the cloud |

Two scanners do the checking. **Gitleaks** searches the full history for leaked
passwords. **Trivy** looks for **vulnerabilities**, which are known weaknesses in
software. The gate job also builds the app once as a test, so a change that breaks it
cannot be merged.

## What the build job does

| Step | Why |
|---|---|
| 1. Get short-lived cloud access | No stored key |
| 2. Build the image and record its digest | Every later step uses this fingerprint |
| 3. Scan the image | Stop if a serious weakness has a fix available |
| 4. Attach the SBOM | So anyone can see what is inside |
| 5. Sign the digest | Proves who built it |
| 6. Attach provenance | Proves where it came from |
| 7. Verify all three | Find mistakes here, not in the cluster |

## What AWS checks before giving access

```mermaid
flowchart TD
    T["Token arrives"] --> A{"Issued by GitHub,<br/>meant for AWS?"}
    A -->|no| X["Refused"]
    A -->|yes| B{"Exactly this repository<br/>and branch?"}
    B -->|no| X
    B -->|yes| R["Access to one registry,<br/>for up to 1 hour"]
    classDef good fill:#e3f3ea,stroke:#2e8b57,color:#12492b
    classDef bad fill:#fbe6e3,stroke:#c0392b,color:#5b1a12
    class R good
    class X bad
```

The repository is matched by its name **and** its permanent ID number:

```text
repo:clintonsenaye@57267374/secure-delivery-platform@1323617369:ref:refs/heads/main
     └── owner ──┘└─ ID ──┘ └───── repository ─────┘└── ID ───┘     └─ branch ──┘
```

Names can be given up and taken by a stranger. ID numbers are never reused.

A pull request gets a different token, so it cannot add images. It can only use a
second, read-only identity to preview Terraform changes.

## What the registry protects

| Rule | Effect |
|---|---|
| Image tags cannot be reused | `sha-abc123` always means the same image |
| Tags starting `sha256-` can change | Room for signing data, which is tied to one digest |
| Old images are deleted automatically | The newest 30 are kept, and signing tags are counted separately |

## What the guard checks

| Policy | Passes only if |
|---|---|
| [require-signed-images](../policies/require-signed-images.yaml) | Our pipeline, on `main`, signed this digest |
| [require-provenance](../policies/require-provenance.yaml) | The record shows our repository, branch and pipeline |

Both policies expect the **Sigstore bundle**, the file format our pipeline uses to store
signatures. If the formats do not match, the guard finds nothing and refuses every image.

Why two? A signature says *who* approved the image. Provenance says *how* it was
made. An attacker would have to defeat both.

**If Kyverno is down, nothing new can start** in the demo area. We chose that on
purpose: a guard who leaves the door open during a break is not a guard.

## The step that needs you

GitHub does not freely run checks on pull requests opened by its own automation.
This stops robots setting off other robots forever. So the deploy pull request
waits for a person:

```mermaid
flowchart LR
    A["Pipeline opens<br/>pull request"] --> B["You approve<br/>the check"] --> C["Check passes"] --> D["You merge"] --> E["Cluster updates"]
```

Approve it within 30 days, or the waiting check expires. If that happens, run the
pipeline again from the Actions tab.

We could store a permanent key to automate this. For a few deployments a week, a
couple of clicks is the better deal. [Decisions](decisions.md) explains more.

Next: [what this protects, and what it does not](security.md).
