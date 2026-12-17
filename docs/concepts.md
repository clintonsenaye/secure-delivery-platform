# Concepts

Every idea this project uses, in plain English. Each one builds on the one
before, so read from top to bottom. It takes about ten minutes.

## 1. Packaging software

A **container image** is a sealed box holding a program and everything it needs
to run. A **container** is that box, opened and running.

```mermaid
flowchart LR
    S["Source code<br/>(the recipe)"] -->|build| I["Image<br/>(the packed box)"]
    I -->|store| R["Registry<br/>(the warehouse)"]
    R -->|run| C["Container<br/>(the box in use)"]
```

A **registry** stores images. Ours is **ECR** (Elastic Container Registry), run
by **AWS** (Amazon Web Services), a company that rents out computing.

## 2. Running software

**Kubernetes** runs containers across many computers and restarts them when they
fail. Some words you will meet:

| Word | Meaning |
|---|---|
| **Cluster** | A group of computers managed together by Kubernetes |
| **Node** | One computer in the cluster |
| **Pod** | The smallest thing Kubernetes runs: usually one container |
| **Deployment** | An instruction such as "always keep two copies of this running" |
| **Namespace** | A named area inside a cluster, like a room in a building |

```mermaid
flowchart TB
    subgraph K["Cluster"]
        D["Deployment:<br/>keep 2 copies running"]
        subgraph N1["Node 1"]
            P1["Pod"]
        end
        subgraph N2["Node 2"]
            P2["Pod"]
        end
        D --> P1
        D --> P2
    end
```

## 3. Tags and digests

This is the most important idea in the project. An image can be named in two ways.

![A tag can be moved to a different box. A digest is calculated from the contents and cannot move](images/tag-and-digest.svg)

- A **tag** is a label, such as `v1.0`. Labels can be moved.
- A **digest** is a fingerprint calculated from the contents. Change one byte and
  the fingerprint changes completely.

Checking a tag tells you about a *name*. Checking a digest tells you about the
*contents*. **This project always checks, signs and runs images by digest.**

## 4. Letting the cluster update itself

**Git** records every change made to a set of files. **GitHub** hosts those files
online. A project's files and history are called a **repository**. Its official
version lives on a branch, or line of work, named `main`.

In **GitOps**, Git holds the one true description of what should be running. A
program inside the cluster keeps reality matched to it. Ours is **ArgoCD**.

```mermaid
flowchart LR
    G["Git<br/>what should run"] --> A["ArgoCD<br/>compares the two"]
    C["Cluster<br/>what is running"] --> A
    A -->|"if different, fix the cluster"| C
```

Think of a thermostat. You set the temperature once, and it keeps the room there.

Look at who starts the conversation. That direction is a security feature:

```mermaid
flowchart LR
    subgraph push["The usual way: push"]
        P1["Pipeline<br/>holds the cluster's key"] -->|"pushes changes in"| K1["Cluster"]
    end
    subgraph pull["Our way: pull"]
        K2["Cluster"] -->|"fetches changes"| G2["Git<br/>holds no key"]
    end
    push ~~~ pull
    classDef bad fill:#fbe6e3,stroke:#c0392b,color:#5b1a12
    classDef good fill:#e3f3ea,stroke:#2e8b57,color:#12492b
    class P1 bad
    class G2 good
```

## 5. Proving who you are without a password

A password or access key works for anyone who copies it. **OIDC** (OpenID Connect)
replaces it with something like a day pass: an issuer you trust confirms who you
are, for a short time only. The pass is called a **token**.

```mermaid
sequenceDiagram
    participant P as Pipeline
    participant G as GitHub
    participant A as AWS
    P->>G: Please confirm who I am
    G-->>P: Token: this repository, branch main
    P->>A: Here is my token
    A->>A: Is it from GitHub? Is it the right repository and branch?
    A-->>P: Access for up to 1 hour
    Note over P,A: Nothing is stored, so there is nothing to steal later
```

## 6. Signing software

A **digital signature** is a tamper-proof seal. It proves two things: who made it,
and that the contents have not changed since.

Signing normally needs a **private key**, a secret that must be guarded for years.
We use **keyless signing**. There is still a key, but it is used once and thrown
away. A tool called **Cosign** does the work, with two public services:

- **Fulcio** issues a **certificate**, a short-lived ID card for the key.
- **Rekor** is a public logbook. Entries can be added but never quietly changed.

```mermaid
flowchart TD
    A["1. Make a new key"] --> B["2. Fulcio checks the pipeline's token<br/>and issues a 10 minute ID card"]
    B --> C["3. Sign the image's digest"]
    C --> D["4. Record the signing in Rekor"]
    D --> E["5. Throw the key away"]
    classDef good fill:#e3f3ea,stroke:#2e8b57,color:#12492b
    class E good
```

**If the ID card lasts ten minutes, how can we check it next month?** The logbook
shows the signing happened while the card was still valid.

## 7. Facts that travel with the software

A signature says *who*. Two signed documents, called **attestations**, add detail:

| Document | Question it answers | Everyday version |
|---|---|---|
| **SBOM** (Software Bill of Materials) | What is inside? | The ingredients list on food |
| **Provenance** | Where, when and from which code was it built? | A certificate of origin |

When a library turns out to be dangerous, the SBOM tells you in minutes whether
you use it. Our provenance follows **SLSA** (say "salsa"), an industry standard for
trustworthy builds.

## 8. The guard at the door

Kubernetes can ask for a second opinion before it accepts anything new. This step
is **admission control**. Our guard is **Kyverno**, and its rules are **policies**.

```mermaid
flowchart TD
    R["Request: run this image"] --> S{"Signed by<br/>our pipeline?"}
    S -->|no| X["Refused"]
    S -->|yes| P{"Provenance shows<br/>our code, branch main?"}
    P -->|no| X
    P -->|yes| L{"Asks only for<br/>safe permissions?"}
    L -->|no| X
    L -->|yes| OK["Runs"]
    classDef good fill:#e3f3ea,stroke:#2e8b57,color:#12492b
    classDef bad fill:#fbe6e3,stroke:#c0392b,color:#5b1a12
    class OK good
    class X bad
```

Kyverno handles the first two questions. The third is built into Kubernetes.

## 9. Describing computers in files

Clicking around a website to create servers is hard to repeat or review.
**Infrastructure as code** means writing the setup in files instead.

- **Terraform** creates cloud resources from files.
- **Ansible** applies settings to existing servers from files.

```mermaid
flowchart LR
    F["Files in Git"] --> P["Plan:<br/>preview the changes"] --> H["A person<br/>reviews it"] --> A["Apply:<br/>make the changes"]
```

## All together

```mermaid
flowchart TB
    subgraph make["Make it"]
        direction LR
        A["Git<br/>records the code"] --> B["Pipeline<br/>proves who it is"] --> C["Image<br/>named by digest"] --> D["Signature and<br/>provenance"]
    end
    subgraph run["Run it"]
        direction LR
        E["Registry<br/>stores it"] --> F["ArgoCD<br/>asks to run it"] --> G["Kyverno<br/>checks it"] --> H["Pod<br/>runs"]
    end
    make --> run
```

Next: [see how the parts connect](architecture.md), or
[follow one change through the pipeline](pipeline.md).
