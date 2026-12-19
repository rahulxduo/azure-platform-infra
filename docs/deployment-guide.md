# Deployment Guide — Bootstrap, OIDC, CI/CD & Cleanup

This guide covers every manual Azure and GitHub prerequisite required before running the automated pipelines. **No real account IDs or credentials are stored in this repository.**

## 1. Prerequisites

- An active Azure subscription (personal/free-credit or enterprise).
- Azure CLI (`az`) authenticated locally for the one-time bootstrap step (`az login`).
- GitHub account/organization hosting both repositories:
  - `azure-platform-infra` (Repo 1)
  - `app-team-infra-pipeline` (Repo 2)
- Terraform `>= 1.7.0` (only needed for local testing or manual CLI runs).

## 2. Step 1 — Bootstrap Remote Terraform State Backend

> [!IMPORTANT]
> Never use a Terraform root module to create the Storage Account that holds its own remote state (circular dependency). Bootstrap it once using Azure CLI (or a separate bootstrap stack).

Run once in your terminal with placeholder values replaced:

```bash
export SUBSCRIPTION_ID="<YOUR_SUBSCRIPTION_ID>"
export LOCATION="eastus"
export STATE_RG="rg-tfstate-platform-eus"
export STATE_SA="sttfstateplatform<unique4chars>" # Globally unique, 3-24 lowercase alphanumeric
export STATE_CONTAINER="tfstate"

az account set --subscription "${SUBSCRIPTION_ID}"

# Register required resource providers (if not already registered)
az provider register --namespace Microsoft.Network
az provider register --namespace Microsoft.Compute
az provider register --namespace Microsoft.Storage

# Create state Resource Group
az group create \
  --name "${STATE_RG}" \
  --location "${LOCATION}" \
  --tags Environment=shared Project=terraform-state Owner=platform-team ManagedBy=CLI Region="${LOCATION}"

# Create hardened state Storage Account (LRS for low cost; use ZRS/GRS in enterprise prod)
az storage account create \
  --name "${STATE_SA}" \
  --resource-group "${STATE_RG}" \
  --location "${LOCATION}" \
  --sku Standard_LRS \
  --kind StorageV2 \
  --min-tls-version TLS1_2 \
  --https-only true \
  --allow-blob-public-access false \
  --default-to-oauth-authentication true

# Enable blob versioning & soft delete for state recovery
az storage account blob-service-properties update \
  --account-name "${STATE_SA}" \
  --resource-group "${STATE_RG}" \
  --enable-versioning true \
  --enable-delete-retention true \
  --delete-retention-days 30

# Create private container for state files (auth via Entra ID, no account keys)
az storage container create \
  --name "${STATE_CONTAINER}" \
  --account-name "${STATE_SA}" \
  --auth-mode login
```

Both environments share the container in a lightweight demo while isolating state via distinct blob keys:

- Dev: `dev/terraform.tfstate`
- Prod: `prod/terraform.tfstate`

For enterprise production, create a dedicated Storage Account in the production subscription.

## 3. Step 2 — Configure Microsoft Entra ID & GitHub OIDC (No Client Secrets)

Because Repo 2 invokes Repo 1's reusable workflow, GitHub's OIDC token identifies **Repo 2** (`app-team-infra-pipeline`) as the repository subject.

Use **separate deployment identities** for `dev`, `prod-plan` (read-only), and `prod` (write):

```bash
export GH_OWNER="rahulxduo"
export CALLER_REPO="app-team-infra-pipeline"
export TENANT_ID="$(az account show --query tenantId -o tsv)"
export STATE_SA_ID="$(az storage account show --name "${STATE_SA}" --resource-group "${STATE_RG}" --query id -o tsv)"

# Helper pattern — repeat for dev, prod-plan, and prod apps:
# 1) Dev deployment identity (read/write dev scope)
DEV_APP_ID="$(az ad app create --display-name "gha-platform-dev" --query appId -o tsv)"
DEV_SP_ID="$(az ad sp create --id "${DEV_APP_ID}" --query id -o tsv)"

az ad app federated-credential create --id "${DEV_APP_ID}" --parameters "{
  \"name\": \"github-dev\",
  \"issuer\": \"https://token.actions.githubusercontent.com\",
  \"subject\": \"repo:${GH_OWNER}/${CALLER_REPO}:environment:dev\",
  \"audiences\": [\"api://AzureADTokenExchange\"]
}"

# Grant least-privilege RBAC (create RG-level scope once RG exists, or scope narrowly)
az role assignment create \
  --assignee-object-id "${DEV_SP_ID}" \
  --assignee-principal-type ServicePrincipal \
  --role "Contributor" \
  --scope "/subscriptions/${SUBSCRIPTION_ID}" # Prefer RG scope in enterprise!

az role assignment create \
  --assignee-object-id "${DEV_SP_ID}" \
  --assignee-principal-type ServicePrincipal \
  --role "Storage Blob Data Contributor" \
  --scope "${STATE_SA_ID}"
```

Repeat the same pattern for:

1. **`gha-platform-prod-plan`**
   - Subject: `repo:<GH_OWNER>/app-team-infra-pipeline:environment:prod-plan`
   - Roles: `Reader` (on prod scope) + `Storage Blob Data Reader` (on state Storage Account — note: if Terraform attempts to acquire a blob lease during `plan`, grant `Storage Blob Data Contributor` scoped only to the state container, or pass `-lock=false` on read-only plans).
2. **`gha-platform-prod`**
   - Subject: `repo:<GH_OWNER>/app-team-infra-pipeline:environment:prod`
   - Roles: `Contributor` (scoped to prod RG / prod subscription) + `Storage Blob Data Contributor` (scoped to prod state container).

> [!NOTE]
> For `.github/workflows/terraform-destroy.yml` (which runs manually from **Repo 1**), configure a separate federated credential with subject `repo:<GH_OWNER>/azure-platform-infra:environment:dev` (and `prod` only if prod destroy is ever needed) so Repo 1's destroy job can authenticate independently.

## 4. Step 3 — Update Repository Placeholders

Replace `<YOUR_GITHUB_ORG_OR_USER>` in:

1. `azure-platform-infra/.github/workflows/terraform-deploy.yml` (`DEFAULT_PLATFORM_REPO`)
2. `azure-platform-infra/.github/workflows/terraform-destroy.yml` (`config_repository` default)
3. `app-team-infra-pipeline/.github/workflows/pipeline.yaml` (`uses:` reference)

Also replace the placeholder `ssh_public_key` and `storage_account_prefix` in Repo 2's `configs/dev.tfvars` and `configs/prod.tfvars` before deploying.

## 5. Step 4 — Configure GitHub Environments & Secrets in Repo 2

Create three Environments in `app-team-infra-pipeline` (**Settings → Environments**):

| Environment | Protection Rules | Secrets |
| --- | --- | --- |
| `dev` | None (optional reviewers) | `AZURE_CLIENT_ID` (dev app ID), `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `TF_STATE_RESOURCE_GROUP`, `TF_STATE_STORAGE_ACCOUNT`, `TF_STATE_CONTAINER` |
| `prod-plan` | None (read-only identity) | `AZURE_CLIENT_ID` (prod-plan app ID), `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `TF_STATE_RESOURCE_GROUP`, `TF_STATE_STORAGE_ACCOUNT`, `TF_STATE_CONTAINER` |
| `prod` | **Required reviewers** (mandatory!), Deployment branches: `main` / tags only | `AZURE_CLIENT_ID` (prod app ID), `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `TF_STATE_RESOURCE_GROUP`, `TF_STATE_STORAGE_ACCOUNT`, `TF_STATE_CONTAINER` |

**Why `secrets: inherit` is used in Repo 2:** GitHub Actions does not allow a caller job using `uses:` to bind an `environment:`. Passing `secrets: inherit` lets the *called* job in Repo 1 bind `environment: dev` / `prod-plan` / `prod` and resolve the right Environment-scoped `AZURE_CLIENT_ID`.

## 6. Step 5 — Validate VM Size & Ubuntu Image Availability

Before deploying to your chosen region, confirm quota and image availability:

```bash
az vm list-skus --location eastus --size Standard_B1s --output table
az vm image list --location eastus --publisher Canonical --offer ubuntu-24_04-lts --sku server --all --output table | tail -n 10
```

## 7. Step 6 — Run Plan, Capture Evidence & Deploy

1. Open a Pull Request in Repo 2 editing `configs/dev.tfvars` → `pipeline.yaml` runs `operation: plan` automatically (never applies on PR).
2. Open the GitHub Actions run → review the **Step Summary** and download the `tfplan-summary-dev-<run_id>` artifact (redacted human-readable plan output; save this for assignment submission evidence).
3. Merge to `main` (runs safe `plan` only).
4. To deploy `dev`, go to **Actions → Azure Infrastructure Pipeline → Run workflow**, choose `environment: dev` and `operation: apply`.
5. To deploy `prod`, run with `environment: prod` and `operation: apply` → GitHub pauses at the `prod` Environment approval gate until a required reviewer approves.

## 8. Step 7 — Safe Cleanup

1. In **Repo 1 (`azure-platform-infra`)**, go to **Actions → Controlled Terraform Destroy → Run workflow**.
2. Select `environment: dev` and type `DESTROY-dev` in `confirm_destroy`.
3. Production destruction is blocked unless repository variable `ALLOW_PROD_DESTROY` is explicitly set to `true` **and** `DESTROY-prod` is entered **and** the `prod` Environment reviewers approve.
4. Once all environments are destroyed and you are completely finished with the challenge, optionally delete the remote state Resource Group (`az group delete --name "${STATE_RG}" --yes`) to eliminate remaining storage charges.
