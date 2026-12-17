# Architecture

What the parts are and how they connect. New to terms such as *cluster*, *image*
or *GitOps*? Read [Concepts](concepts.md) first.

## The whole system

```mermaid
flowchart TB
    DEV["Developer"] -->|"pull request"| REPO

    subgraph GH["GitHub"]
        REPO["Repository<br/>code and settings"]
        PIPE["Pipeline<br/>GitHub Actions"]
        REPO -->|"change merged"| PIPE
        PIPE -->|"proposes new version"| REPO
    end

    subgraph SIG["Sigstore, public service"]
        FR["Fulcio and Rekor"]
    end

    subgraph AWS["AWS"]
        IAM["IAM<br/>checks identity"]
        ECR["ECR registry<br/>signed images"]
    end

    subgraph K8S["Local cluster"]
        ARGO["ArgoCD"]
        KYV["Kyverno"]
        APP["Demo app"]
        ARGO -->|"asks to run"| KYV
        KYV -->|"allows"| APP
    end

    PIPE -->|"token"| IAM
    PIPE -->|"image and signature"| ECR
    PIPE -->|"signs with"| FR
    ARGO -->|"reads settings"| REPO
    KYV -->|"reads signature"| ECR
```

**IAM** (Identity and Access Management) is the AWS service that decides who may
do what. **GitHub Actions** runs our pipeline. **Sigstore** is the free public
project behind Cosign, Fulcio and Rekor.

No arrow points *into* the cluster from outside. It always makes the first move.

## Where each part runs

```mermaid
flowchart TB
    subgraph L["Your computer: free"]
        L1["Cluster, made with kind"]
        L2["ArgoCD, Kyverno, demo app"]
    end
    subgraph C["AWS ci: about $0.01 a month, always on"]
        C1["Registry"]
        C2["Pipeline's identity"]
    end
    subgraph D["AWS dev: about $0.18 an hour, delete after use"]
        D1["Network"]
        D2["EKS cluster"]
        D3["Its own registry"]
    end
    subgraph P["AWS prod: never built"]
        P1["Planned on Terraform changes<br/>to catch mistakes"]
    end
    L ~~~ C
    D ~~~ P
```

**kind** runs a small Kubernetes cluster on your own computer. **EKS** (Elastic
Kubernetes Service) is Kubernetes run by AWS.

`ci` is separate from `dev` so that deleting the costly cluster does not delete
the signed images.

| | dev | prod (planned only) |
|---|---|---|
| Computers | 2 small, can be reclaimed by AWS at short notice | 2 medium, reserved for us |
| Can grow to | 3 | 4 |
| Keeps logs for | 7 days | 30 days |
| Records network traffic | No | Yes |
| Can delete stored images | Yes | No |

Both use the same Terraform modules with different values. A **module** is a
reusable block of Terraform.

## The cloud network

Used by `dev`. A **VPC** (Virtual Private Cloud) is a private network inside AWS. We
split it into **subnets**, or smaller sections, across two **availability zones**,
which are separate data centres.

```mermaid
flowchart TB
    NET(("Internet"))
    YOU["Your computer"]
    subgraph VPC["VPC 10.0.0.0/16"]
        IGW["Internet gateway"]
        subgraph PUB["Public subnets"]
            NAT["NAT gateway<br/>outgoing only"]
        end
        subgraph PRI["Private subnets, no public addresses"]
            N1["Node, zone A"]
            N2["Node, zone B"]
        end
    end
    API["EKS control plane<br/>the cluster's brain"]
    YOU -->|"allowed address only"| API
    API --- N1
    API --- N2
    N1 --> NAT
    N2 --> NAT
    NAT --> IGW --> NET
```

A **NAT gateway** is a one-way door: nodes can call out, but nobody can call in.
There is no route from the internet to a node, which is stronger than a rule that
says "do not enter".

## How the cluster installs itself

One file is applied by hand, once. It tells ArgoCD where to look, and ArgoCD does
the rest. This is the **app-of-apps** pattern: one app that installs the others.

```mermaid
flowchart TD
    H["You apply one file, once"] --> ROOT["Root app"]
    ROOT --> K["1st: Kyverno<br/>the guard"]
    ROOT --> P["2nd: policies<br/>the guard's rules"]
    ROOT --> A["3rd: demo app<br/>the thing being guarded"]
    K -.->|"then"| P -.->|"then"| A
```

**The order matters.** If the app started first, it would run before anyone was
checking, and nothing would look wrong. ArgoCD calls these steps **sync waves**. It
waits for each one to be healthy before it starts the next.

| Setting | What it does |
|---|---|
| Self-heal | Undoes changes made directly to the cluster |
| Prune | Deletes from the cluster what was deleted from Git |

To add an app, add one file under `platform/apps/`. Only ArgoCD `Application`
files belong there; the app's own files go in `platform/manifests/`.

## The demo app

A small web service written in Go. It is boring on purpose, because the platform is the
point.

| Address | Shows |
|---|---|
| `/` | A greeting, and which pod answered |
| `/healthz` | Whether it is healthy |
| `/version` | Which code and image it came from |
| `/metrics` | Numbers for monitoring tools |

Its image holds almost nothing except the program: no command line and no package
installer. An attacker who gets in finds no tools to use. It also runs without
administrator rights and cannot write to its own disk.

## Terraform layout

```mermaid
flowchart LR
    B["bootstrap<br/>run once"] -->|"creates storage for"| S["State files"]
    subgraph E["Environments"]
        CI["ci"]
        DEV["dev"]
        PROD["prod"]
    end
    subgraph M["Modules"]
        GO["github_oidc"]
        RG["registry"]
        NW["network"]
        CL["cluster"]
    end
    E -->|"read and write"| S
    CI --> GO
    CI --> RG
    DEV --> RG
    DEV --> NW
    DEV --> CL
    PROD --> RG
    PROD --> NW
    PROD --> CL
```

**State** is Terraform's record of what it has created. It lives in **S3**, the AWS
file storage service, encrypted and with old versions kept for 90 days. A lock stops
two people changing it at once.

## Ordinary Linux servers

The Ansible role in `ansible/` secures Ubuntu servers: login by key only, a
firewall, an activity log, automatic security updates and password rules. It
follows **CIS**, a widely used security checklist.

It is **not** used on cluster nodes. Those are replaced when they go wrong, not repaired.
See [the role's own guide](../ansible/roles/cis_baseline/README.md).

## Cost

| `dev`, while running | Per hour |
|---|---|
| EKS control plane | $0.100 |
| NAT gateway and its public address | $0.055 |
| Two small nodes and their disks | $0.021 |
| **Total** | **about $0.18, or $130 a month** |

Most of this is charged even when nothing is running. Check current AWS prices
before you leave anything on.

Next: [follow one change through the pipeline](pipeline.md).
