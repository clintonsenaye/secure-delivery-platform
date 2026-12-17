# Setup

Run the project yourself. Unfamiliar word? See [Concepts](concepts.md).

## The route

```mermaid
flowchart LR
    A["1. Install tools"] --> B["2. Make it yours"] --> C["3. Create the<br/>cloud parts"] --> D["4. Build the<br/>first image"] --> E["5. Start the<br/>local cluster"]
```

## 1. Install the tools

You need Docker, kind, kubectl, Helm, Terraform 1.12 or newer, the AWS CLI, the GitHub
CLI (`gh`), Cosign and jq. See what is missing:

```bash
make check-tools
```

You also need an AWS account and a **public** GitHub repository. ArgoCD reads it
without a password, so a private one will not work.

## 2. Make it yours

Copy the repository: press **Fork** on GitHub, then clone your copy. In a fork, also
open the **Actions** tab and switch workflows on.

Everything that belongs to you is in one file, `settings.env`:

| Setting | Example |
|---|---|
| `GITHUB_REPOSITORY` | `your-name/secure-delivery-platform` |
| `AWS_REGION` | `eu-west-2` |
| `RESOURCE_OWNER` | `your-name` |

Change those three lines on a new branch. Then sign in and apply them:

```bash
git switch -c make-it-mine
gh auth login
aws login             # or your usual way of signing in to AWS
make setup
```

`make setup` does two things:

```mermaid
flowchart LR
    S["settings.env"] --> M["make setup"]
    G["ID numbers from<br/>GitHub and AWS"] --> M
    M --> P["Shared files<br/>whose signature to trust,<br/>where ArgoCD looks"]
    M --> L["Private files<br/>settings for Terraform,<br/>never added to Git"]
```

It never changes a private file that already exists. To make one again, delete it first.

## 3. Create the cloud parts

```bash
make bootstrap        # once: create the storage for Terraform's records
make plan ENV=ci      # preview the registry and the pipeline's identity
make apply ENV=ci     # create them, for about $0.01 a month
make setup-github     # set up your GitHub repository
```

The last command gives the pipeline its settings, lets it open pull requests, and
protects `main` so that every change needs a pull request. No secrets are stored.

**Keep `ci` running.** It stores the images your cluster uses.

## 4. Build the first image

1. Commit your changes, push the branch, and open a pull request **in your own
   repository**. Merge it when the check passes. This starts the first build.
2. When the build finishes, open the new pull request named `deploy: demo-app ...`.
3. Approve its waiting check, and let it pass.
4. Merge it, then run `git switch main` and `git pull`.

## 5. Start the local cluster

```bash
make up               # create the cluster
make argocd-up        # install everything, and confirm the guard is in place
make argocd-status    # every app should say Synced and Healthy
make demo-ui          # open http://localhost:8082
```

Check the signature of the image that is running. Cosign needs its own login to the
registry, which also lasts 12 hours:

```bash
REGISTRY=$(terraform -chdir=terraform/environments/ci output -raw ecr_registry)
aws ecr get-login-password --region "$(terraform -chdir=terraform/environments/ci output -raw aws_region)" \
  | docker login --username AWS --password-stdin "$REGISTRY"
make verify-running-image
```

## Everyday commands

| Command | What it does |
|---|---|
| `make help` | List the main commands |
| `make argocd-ui` | Open ArgoCD at http://localhost:8081, user `admin` |
| `make argocd-password` | Show the first password |
| `make ecr-login` | Renew the 12 hour registry token |
| `make check-policies` | Confirm the guard is in place |
| `make lint` | Check the code |
| `make down` | Delete the local cluster |

## Optional: a real cloud cluster

**This costs about $0.18 an hour.** Delete it when you finish.

```bash
make plan ENV=dev
make apply ENV=dev
make kubeconfig ENV=dev
make destroy ENV=dev CONFIRM=yes
```

## When something goes wrong

| You see | Likely cause | Try |
|---|---|---|
| `ImagePullBackOff` or a 401 error | The registry token expired | `make ecr-login` |
| `no matching signatures` | An expired token, or the wrong identity in `policies/` | `make ecr-login`, then `make check-github` |
| `not authorized to perform sts:AssumeRoleWithWebIdentity` | The repository name or ID does not match | `make check-github` shows both values |
| `EntityAlreadyExists` for an OIDC provider | Your AWS account already trusts GitHub | Add `create_github_oidc_provider = false` to `terraform/environments/ci/terraform.tfvars` |
| `Unable to connect` to the cloud cluster | Your internet address changed | Update `public_access_cidrs` in `terraform/environments/dev/terraform.tfvars`, then plan and apply |
| `GH013` | Something tried to change `main` directly | Use a pull request |
| The deploy check never starts | It is waiting for a person | Approve it on the pull request page |
| `NOT READY` from `make check-policies` | The policies are missing or were rejected | `make lint-policies` |
| `Repository not found` in ArgoCD | The repository is private | Make it public |

## Lost the bootstrap state file?

Its state stays on your computer, because it creates the storage that all other state
uses. The bucket keeps working without it. To reconnect:

```bash
cd terraform/bootstrap
terraform init
terraform import aws_s3_bucket.state secure-delivery-tfstate-ACCOUNT_ID-REGION
terraform plan      # read this before applying anything
```

Next: [try the demonstrations](demonstrations.md).
