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

Skip this if you own the original repository. After copying it, replace
`clintonsenaye/secure-delivery-platform` with your own `owner/name` in:

| File | What it controls |
|---|---|
| `policies/*.yaml` | Whose signature the guard accepts |
| `platform/bootstrap/root-app.yaml` | Where ArgoCD looks |
| `platform/apps/demo-app/application.yaml` | Where the app's files are |
| `platform/apps/kyverno-policies/application.yaml` | Where the policies are |
| `app/src/Dockerfile` | The source link stored in the image |

## 3. Create the cloud parts

Sign in to AWS, then create the storage for Terraform's records. You do this once.

```bash
cp terraform/bootstrap/terraform.tfvars.example terraform/bootstrap/terraform.tfvars
# edit the new file: set owner
make bootstrap
terraform -chdir=terraform/bootstrap output -raw backend_hcl > terraform/environments/ci/backend.hcl
```

Next, create the registry and the pipeline's identity. This costs about $0.01 a month.

```bash
cp terraform/environments/ci/terraform.tfvars.example terraform/environments/ci/terraform.tfvars
# edit the new file. These commands print the values you need:
gh api repos/OWNER/NAME --jq '{github_owner_id: .owner.id, github_repository_id: .id}'
terraform -chdir=terraform/bootstrap output -raw state_bucket_arn

make plan ENV=ci      # preview
make apply ENV=ci     # create
make ci-config        # print the settings for GitHub
```

In GitHub, open **Settings, Secrets and variables, Actions, Variables** and add the
values printed by the last command. There are no secrets to add.

Also allow Actions to open pull requests: **Settings, Actions, General, Workflow
permissions**.

**Keep `ci` running.** It stores the images your cluster uses.

## 4. Build the first image

1. Merge a change to `main`, or start **build-sign-attest** from the Actions tab.
2. When it finishes, open the new pull request named `deploy: demo-app ...`.
3. Approve its waiting check, and let it pass. If there is none, close and reopen the pull request.
4. Merge it, then run `git pull`.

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
aws ecr get-login-password --region eu-west-2 \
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
terraform -chdir=terraform/bootstrap output -raw backend_hcl > terraform/environments/dev/backend.hcl
cp terraform/environments/dev/terraform.tfvars.example terraform/environments/dev/terraform.tfvars
# edit the new file: set owner and your own internet address
make plan ENV=dev
make apply ENV=dev
make kubeconfig ENV=dev
make destroy ENV=dev CONFIRM=yes
```

## When something goes wrong

| You see | Likely cause | Try |
|---|---|---|
| `ImagePullBackOff` or a 401 error | The registry token expired | `make ecr-login` |
| `no matching signatures` | An expired token, or the wrong identity in `policies/` | `make ecr-login`, then compare with `make ci-config` |
| `not authorized to perform sts:AssumeRoleWithWebIdentity` | The repository name or ID does not match | Compare the two lines in `make ci-config` |
| `GH013` | Something tried to change `main` directly | Use a pull request |
| The deploy check never starts | It is waiting for a person | Approve it on the pull request page |
| `NO ADMISSION POLICIES ARE INSTALLED` | The policies were rejected | `make lint-policies` |
| `Repository not found` in ArgoCD | The repository is private | Make it public |

## Lost the bootstrap state file?

Its state stays on your computer, because it creates the storage that all other state
uses. The bucket keeps working without it. To reconnect:

```bash
cd terraform/bootstrap
terraform init
terraform import aws_s3_bucket.state secure-delivery-tfstate-ACCOUNT_ID-eu-west-2
terraform plan      # read this before applying anything
```

Next: [try the demonstrations](demonstrations.md).
