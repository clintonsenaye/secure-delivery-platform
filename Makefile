# Commands for this project. Run `make help` to list them.
#
# Costs:
#   make up              free, runs on your machine
#   make apply ENV=ci    about $0.01 a month, leave it running
#   make apply ENV=dev   about $0.18 an hour, destroy it when you finish

SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c
.DEFAULT_GOAL := help

# The environment to use, for example: make plan ENV=prod
ENV ?= dev

ENV_FOLDER   := terraform/environments/$(ENV)
CLUSTER_NAME := secure-delivery
KUBECTL      := kubectl --context kind-$(CLUSTER_NAME)

.PHONY: help setup setup-github check-github up down status argocd-up argocd-down argocd-status argocd-password argocd-ui demo-ui \
        ecr-login check-policies kyverno-status supply-chain-status verify-running-image \
        bootstrap init plan apply destroy kubeconfig cost \
        lint lint-tf lint-yaml lint-ansible lint-policies scan scan-checkov scan-trivy \
        fmt validate check-tools clean check-env check-cluster

help: ## List the commands
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | sed 's/:.*## /|/' | column -t -s '|'
	@echo
	@echo "Commands that use AWS need ENV=ci, ENV=dev or ENV=prod. The default is dev."

# Make it yours

setup: ## Apply settings.env to the project. Run once
	@scripts/set-repository.sh
	@scripts/create-private-files.sh

setup-github: ## Set up the GitHub repository, after creating ci
	@scripts/setup-github.sh

check-github: ## Check that GitHub, AWS and the policies agree
	@scripts/check-github.sh

# Local cluster

up: ## Create the local cluster
	@if kind get clusters 2>/dev/null | grep -qx "$(CLUSTER_NAME)"; then \
	  echo "The cluster already exists. To start again, run: make down"; \
	else \
	  kind create cluster --config kind/kind-cluster.yaml --wait 120s; \
	fi

down: ## Delete the local cluster
	kind delete cluster --name $(CLUSTER_NAME)

status: check-cluster ## Show the cluster's nodes and pods
	$(KUBECTL) get nodes,pods --all-namespaces

# ArgoCD and the demo app

argocd-up: check-cluster ## Install ArgoCD, which installs everything else
	@scripts/install-argocd.sh

argocd-status: check-cluster ## Show the state of every app
	@$(KUBECTL) get applications --namespace argocd
	@echo
	@$(KUBECTL) get deployments,pods,services --namespace demo

argocd-password: check-cluster ## Show the first ArgoCD password
	@$(KUBECTL) get secret argocd-initial-admin-secret --namespace argocd \
	  --output jsonpath='{.data.password}' | base64 --decode
	@echo

argocd-ui: check-cluster ## Open ArgoCD at http://localhost:8081
	@echo "Open http://localhost:8081 and log in as admin. Press Ctrl-C to stop."
	@$(KUBECTL) port-forward service/argocd-server --namespace argocd 8081:80

demo-ui: check-cluster ## Open the demo app at http://localhost:8082
	@echo "Open http://localhost:8082. Press Ctrl-C to stop."
	@$(KUBECTL) port-forward service/demo-app --namespace demo 8082:80

# A dash before a command means "carry on if this fails".
argocd-down: check-cluster ## Remove ArgoCD and everything it installed. Needs CONFIRM=yes
	@if [ "$(CONFIRM)" != "yes" ]; then \
	  echo "This removes ArgoCD and every app. To continue: make argocd-down CONFIRM=yes"; \
	  exit 1; \
	fi
	-$(KUBECTL) delete --filename platform/bootstrap/root-app.yaml --ignore-not-found --timeout=60s
	-$(KUBECTL) delete applications --all --namespace argocd --timeout=180s
	-helm uninstall argocd --namespace argocd --kube-context kind-$(CLUSTER_NAME)
	-$(KUBECTL) delete namespace argocd --ignore-not-found --timeout=120s
	@# Kyverno creates these itself. If left behind, they block new pods.
	-$(KUBECTL) delete validatingwebhookconfiguration,mutatingwebhookconfiguration \
	  --selector webhook.kyverno.io/managed-by=kyverno --ignore-not-found --timeout=60s
	-$(KUBECTL) delete namespace kyverno --ignore-not-found --timeout=120s

# Image signing and the guard

ecr-login: check-cluster ## Renew the cluster's registry login, which lasts 12 hours
	@scripts/ecr-login.sh

check-policies: check-cluster ## Check that the guard is in place
	@scripts/check-policies.sh

kyverno-status: check-cluster ## Show the policies, the Kyverno pods and recent events
	@$(KUBECTL) get clusterpolicies \
	  --output custom-columns='POLICY:.metadata.name,ACTION:.spec.rules[*].verifyImages[*].failureAction,IF KYVERNO IS DOWN:.spec.failurePolicy'
	@echo
	@$(KUBECTL) get pods --namespace kyverno
	@echo
	@$(KUBECTL) get events --namespace demo --sort-by=.lastTimestamp | tail -12
	@echo
	@scripts/check-policies.sh

supply-chain-status: kyverno-status ## Show the same, and the images that are running
	@echo
	@$(KUBECTL) get pods --namespace demo \
	  --output custom-columns='POD:.metadata.name,STATUS:.status.phase,IMAGE:.spec.containers[0].image'

verify-running-image: check-cluster ## Check the signature of the running image
	@scripts/verify-running-image.sh

# AWS

bootstrap: ## Create the bucket for Terraform's state. Run once
	terraform -chdir=terraform/bootstrap init -input=false
	terraform -chdir=terraform/bootstrap apply

init: check-env ## Prepare Terraform for ENV
	@if [ ! -f $(ENV_FOLDER)/backend.hcl ]; then \
	  echo "Missing $(ENV_FOLDER)/backend.hcl. To create it, run: make setup"; exit 1; \
	fi
	terraform -chdir=$(ENV_FOLDER) init -input=false -backend-config=backend.hcl

plan: init ## Preview changes to ENV
	@if [ ! -f $(ENV_FOLDER)/terraform.tfvars ]; then \
	  echo "Missing $(ENV_FOLDER)/terraform.tfvars. To create it, run: make setup"; exit 1; \
	fi
	terraform -chdir=$(ENV_FOLDER) plan -input=false -out=tfplan

# Applies the saved plan, so what you reviewed is exactly what is created.
apply: check-env ## Create or update ENV, using the plan you reviewed. Costs money
	@if [ "$(ENV)" = "prod" ]; then \
	  echo "prod is only previewed, never created. Use: make plan ENV=prod"; exit 1; \
	fi
	@if [ ! -f $(ENV_FOLDER)/tfplan ]; then \
	  echo "There is no saved plan. Run this first: make plan ENV=$(ENV)"; exit 1; \
	fi
	terraform -chdir=$(ENV_FOLDER) apply -input=false tfplan
	@rm -f $(ENV_FOLDER)/tfplan

destroy: check-env ## Delete ENV. Needs CONFIRM=yes
	@if [ "$(ENV)" = "prod" ]; then \
	  echo "prod is never created, so there is nothing to delete."; exit 1; \
	fi
	@if [ "$(ENV)" = "ci" ]; then \
	  echo "Warning: ci holds the images your cluster runs. Without them, new pods cannot start."; \
	fi
	@if [ "$(CONFIRM)" != "yes" ]; then \
	  echo "This deletes all of $(ENV). To continue: make destroy ENV=$(ENV) CONFIRM=yes"; exit 1; \
	fi
	terraform -chdir=$(ENV_FOLDER) destroy

kubeconfig: check-env ## Connect kubectl to the cloud cluster (dev only)
	@if [ "$(ENV)" != "dev" ]; then \
	  echo "Only dev has a cloud cluster."; exit 1; \
	fi
	aws eks update-kubeconfig \
	  --region "$$(terraform -chdir=$(ENV_FOLDER) output -raw aws_region)" \
	  --name "$$(terraform -chdir=$(ENV_FOLDER) output -raw cluster_name)"

cost: ## Show what each part costs
	@echo "Local cluster   free"
	@echo "ci              about \$$0.01 a month"
	@echo "dev             about \$$0.18 an hour, or \$$130 a month if left running"
	@echo "prod            free, because it is never created"

# Checks

lint: lint-tf lint-yaml lint-ansible lint-policies scan ## Run every check. Skips tools you do not have

lint-tf: validate ## Check the Terraform code
	terraform fmt -check -recursive terraform/
	@scripts/run-if-installed.sh tflint --init
	@scripts/run-if-installed.sh tflint --recursive --config="$(CURDIR)/.tflint.hcl"

lint-yaml: ## Check the YAML files
	@scripts/run-if-installed.sh yamllint -c .yamllint.yml ansible/ kind/ platform/ policies/ .github/

lint-ansible: ## Check the Ansible code
	@cd ansible && ../scripts/run-if-installed.sh ansible-lint site.yml roles/

# The cluster finds mistakes that offline tools miss.
lint-policies: ## Ask the local cluster to check the policies
	@if $(KUBECTL) get crd clusterpolicies.kyverno.io >/dev/null 2>&1; then \
	  $(KUBECTL) apply --dry-run=server --filename policies/; \
	else \
	  echo "Skipped: checking the policies needs a local cluster with Kyverno."; \
	fi

scan: scan-checkov scan-trivy ## Run both security scans

scan-checkov: ## Look for unsafe Terraform settings with Checkov
	@scripts/run-if-installed.sh checkov --directory terraform/ --framework terraform \
	  --quiet --compact --download-external-modules false

scan-trivy: ## Look for unsafe settings and secrets with Trivy
	@scripts/run-if-installed.sh trivy config terraform/ --severity HIGH,CRITICAL --exit-code 1 \
	  --ignorefile .trivyignore.yaml
	@scripts/run-if-installed.sh trivy fs . --scanners secret --severity MEDIUM,HIGH,CRITICAL --exit-code 1

# Tools

fmt: ## Tidy the Terraform files
	terraform fmt -recursive terraform/

validate: ## Check that the Terraform code is valid
	@for folder in terraform/modules/* terraform/environments/* terraform/bootstrap; do \
	  echo "Checking $$folder"; \
	  terraform -chdir="$$folder" init -backend=false -input=false >/dev/null; \
	  terraform -chdir="$$folder" validate; \
	done

check-tools: ## Show which tools are installed
	@for tool in docker kind kubectl helm terraform aws gh cosign jq yq \
	             tflint yamllint checkov trivy shellcheck ansible ansible-lint; do \
	  if command -v $$tool >/dev/null; then echo "installed  $$tool"; else echo "missing    $$tool"; fi; \
	done

clean: ## Delete Terraform's temporary files
	find terraform -type d -name .terraform -prune -exec rm -rf {} +
	find terraform -type f -name tfplan -delete

# Used by the commands above

check-env:
	@case "$(ENV)" in \
	  ci|dev|prod) ;; \
	  *) echo "ENV must be ci, dev or prod, not '$(ENV)'."; exit 1 ;; \
	esac

check-cluster:
	@if ! $(KUBECTL) cluster-info >/dev/null 2>&1; then \
	  echo "Cannot reach the local cluster. To create it, run: make up"; exit 1; \
	fi
