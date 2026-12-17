# Secure Delivery Platform

**Nothing runs here unless it can prove where it came from.**

![A change is written, reviewed, built and sealed, stored, then checked by a guard before it runs](docs/images/journey.svg)

Picture a building with a guard at the door. The guard accepts parcels from one
trusted factory only, and every parcel must carry that factory's unbroken seal.
No seal, no entry. A seal from somebody else? Still no entry.

This project does the same thing for software.

## The problem

Most systems check who may *log in*. Far fewer check whether the software they
are about to run is the software their team actually built.

```mermaid
flowchart LR
    A["Team writes<br/>good code"] --> B["Code is built<br/>into software"]
    B --> C["Software waits<br/>in storage"]
    C --> D["Software runs"]
    X["Attacker swaps it here"] -.-> C
    classDef bad fill:#fbe6e3,stroke:#c0392b,color:#5b1a12
    class X bad
```

If the swap goes unnoticed, the attacker's code runs with your name on it. This
is called a **supply chain attack**: attacking the steps between writing software
and running it, instead of the software itself.

## The solution

| Step | What happens | Everyday version |
|---|---|---|
| 1. Write | A person changes the code | Designing a product |
| 2. Review | The change is proposed in a **pull request**, a page where others can check it first | A second pair of eyes |
| 3. Build and seal | A **pipeline**, an automatic series of steps, builds the software and signs it | The factory packs and seals the parcel |
| 4. Store | The result goes into a private **registry**, a storage service for built software | The warehouse |
| 5. Check | The **cluster**, the group of computers that runs the software, verifies the signature | The guard at the door |

The guard asks **who** sealed the parcel, not just whether it has a seal:

```mermaid
flowchart LR
    U["Not signed"] --> G{"Guard"}
    P["Signed by<br/>someone else"] --> G
    T["Signed by<br/>our pipeline"] --> G
    G -->|"refused"| N["Does not run"]
    G -->|"allowed"| Y["Runs"]
    classDef good fill:#e3f3ea,stroke:#2e8b57,color:#12492b
    classDef bad fill:#fbe6e3,stroke:#c0392b,color:#5b1a12
    class T,Y good
    class U,P,N bad
```

## No stored passwords in the pipeline

Stolen passwords and keys are a common way in. So the pipeline stores none.
Each one was replaced by something short-lived, or removed completely:

| Usual secret | Replaced by |
|---|---|
| A cloud access key | A short-lived proof of identity |
| A password to the cluster | The cluster fetches its own updates, so nobody needs to push |
| A private signing key | A key that is used once and thrown away |

## Read next

```mermaid
flowchart TD
    S{"What do you want?"}
    S -->|"Understand the ideas"| C["Concepts"]
    S -->|"See how it is built"| A["Architecture"]
    S -->|"Follow one change"| P["Pipeline"]
    S -->|"Run it yourself"| R["Setup"]
    S -->|"Judge how safe it is"| X["Security"]
```

| Guide | What you get |
|---|---|
| [Concepts](docs/concepts.md) | Every idea in plain English. **Start here if you are new.** |
| [Architecture](docs/architecture.md) | The parts and how they connect |
| [Pipeline](docs/pipeline.md) | One change, from keyboard to running software |
| [Security](docs/security.md) | What is protected, and what is not |
| [Decisions](docs/decisions.md) | Why it is built this way, and three failures that taught us something |
| [Setup](docs/setup.md) | Run it yourself, and fix common problems |
| [Demonstrations](docs/demonstrations.md) | Three live demos you can perform |
| [Evidence](evidence/README.md) | Screenshots and logs |

## What it costs

| What you run | Cost |
|---|---|
| The local cluster, on your own computer | Free |
| `ci`: the registry and the pipeline's identity | About $0.01 a month |
| `dev`: a real cloud cluster | About $0.18 an hour. **Delete it the same day.** |
| `prod`: checked, never built | Free |

## What is in each folder

```text
.github/workflows/   the pipeline
app/src/             a small demo app, boring on purpose
policies/            the guard's rules
platform/            everything the cluster installs for itself
terraform/           the cloud resources, written as code
ansible/             security settings for ordinary Linux servers
kind/                the free local cluster
scripts/             the longer commands that `make` runs
settings.env         the three settings to change in your own copy
docs/  evidence/     guides and proof
```

## Licence

[MIT](LICENSE). You are free to copy, change and use this project.
