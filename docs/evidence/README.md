# Development Terraform Plan Evidence

> [!WARNING]
> **Status: BLOCKED — Real `terraform plan` has NOT been executed yet.**
> No synthetic or fabricated plan output has been placed in `dev-terraform-plan.txt`.

## Summary Metadata

| Field | Value |
| --- | --- |
| **Environment** | `dev` |
| **Execution directory** | `code/azure-platform-infra/environments/dev` |
| **Variables file** | `code/app-team-infra-pipeline/configs/dev.tfvars` |
| **Backend configuration** | `azurerm` (`key = "dev/terraform.tfstate"`, `use_azuread_auth = true`) |
| **Terraform version** | Not installed locally (required: `>= 1.7.0, < 2.0.0`; CI pins `1.9.8`) |
| **Provider constraint** | `hashicorp/azurerm ~> 4.0` |
| **Azure region** | `eastus` (configured in `configs/dev.tfvars`) |
| **Plan execution method** | Local CLI (blocked) or GitHub Actions `terraform-deploy.yml` (pending setup) |
| **Actual execution result** | **BLOCKED** — `terraform`, `az`, Azure authentication, and backend config are unavailable |
| **Planned resource changes** | **Not generated** (will be recorded once a real plan runs) |
| **Expected evidence file** | `docs/evidence/dev-terraform-plan.txt` (not created yet to avoid synthetic output) |
| **Cloud resources deployed** | None (`terraform apply` was not executed) |

## Blockers Encountered

Live checks performed in this environment returned:

1. **`terraform` CLI:** `NOT FOUND`
2. **Azure CLI (`az`):** `NOT FOUND` (Azure authentication and subscription state could not be verified)
3. **Environment variables (presence only, no values exposed):**
   - `ARM_SUBSCRIPTION_ID`: `UNSET`
   - `ARM_TENANT_ID`: `UNSET`
   - `ARM_CLIENT_ID`: `UNSET`
   - `ARM_USE_OIDC`: `UNSET`
   - `ARM_USE_AZUREAD`: `UNSET`
   - `TF_STATE_RESOURCE_GROUP`: `UNSET`
   - `TF_STATE_STORAGE_ACCOUNT`: `UNSET`
   - `TF_STATE_CONTAINER`: `UNSET`
4. **Configuration placeholders still pending user values:**
   - `app-team-infra-pipeline/configs/dev.tfvars`: `ssh_public_key` is still a placeholder (`ReplaceWithYourActual...`). Azure validates real OpenSSH key material when planning/applying `azurerm_linux_virtual_machine`.
   - GitHub repository owner (`rahulxduo`) has been configured in both repositories' workflows; Azure OIDC and GitHub Environments remain pending.

Per policy, remote state configuration was **not** bypassed and local state was **not** substituted.

## Exact Steps to Generate Real Plan Evidence (Local CLI)

### 1. Install Prerequisites (macOS)

```bash
brew install hashicorp/tap/terraform azure-cli
terraform version
az version
```

### 2. Authenticate to Azure and Bootstrap Remote State (One-Time)

If the remote state Storage Account does not exist yet, follow **Section 2** of [`docs/deployment-guide.md`](../deployment-guide.md). Then authenticate and export backend variables (replace placeholders with your values; do not commit them):

```bash
az login
export ARM_SUBSCRIPTION_ID="<YOUR_SUBSCRIPTION_ID>"
az account set --subscription "${ARM_SUBSCRIPTION_ID}"

export TF_STATE_RESOURCE_GROUP="<YOUR_STATE_RG>"
export TF_STATE_STORAGE_ACCOUNT="<YOUR_STATE_STORAGE_ACCOUNT>"
export TF_STATE_CONTAINER="tfstate"
```

### 3. Replace Placeholder SSH Public Key in Repo 2

Generate or inspect your public key (`~/.ssh/id_ed25519.pub` — **never** paste a private key) and update `ssh_public_key` in `code/app-team-infra-pipeline/configs/dev.tfvars`. Change `storage_account_prefix` if `ordsvcdeveusst` is already taken globally in Azure.

### 4. Initialise, Format Check, Validate, and Generate Real Plan

```bash
cd code/azure-platform-infra/environments/dev

# Initialize with existing remote azurerm backend (use_azuread_auth = true)
terraform init -input=false \
  -backend-config="resource_group_name=${TF_STATE_RESOURCE_GROUP}" \
  -backend-config="storage_account_name=${TF_STATE_STORAGE_ACCOUNT}" \
  -backend-config="container_name=${TF_STATE_CONTAINER}"

# Check formatting and validate
terraform fmt -check -recursive ../..
terraform validate

# Generate binary plan (Git-ignored as tfplan) — do NOT run terraform apply
terraform plan -input=false -no-color \
  -var-file="../../../app-team-infra-pipeline/configs/dev.tfvars" \
  -out=tfplan

# Export human-readable text output
terraform show -no-color tfplan > ../../docs/evidence/dev-terraform-plan.txt

# Immediately delete local binary plan file
rm -f tfplan
```

> **Alternative (GitHub Actions):** Once both repos are pushed and OIDC/GitHub Environments are configured, open a PR in `app-team-infra-pipeline` touching `configs/dev.tfvars` (or run **Actions → Azure Infrastructure Pipeline → Run workflow** with `environment: dev`, `operation: plan`). Download the redacted `tfplan-summary-dev-<run_id>` artifact and save it as `docs/evidence/dev-terraform-plan.txt`.

## Evidence Sanitisation Checklist (Before Committing to GitHub)

Before committing `docs/evidence/dev-terraform-plan.txt` to a public repository, inspect it and redact any sensitive or personal data:

- [ ] Replace real Azure subscription IDs with `<SUBSCRIPTION_ID>`
- [ ] Replace real tenant IDs or client IDs with `<TENANT_ID>` / `<CLIENT_ID>`
- [ ] Replace personal email comments inside `ssh_public_key` (or truncate key material to `<SSH_PUBLIC_KEY>`)
- [ ] Verify no tokens, passwords, connection strings, or storage keys appear
- [ ] Confirm `tfplan` (binary plan) and `*.tfstate` are **deleted / not staged** (`git status`)
- [ ] Update this `README.md` with the real Terraform version, execution date, and actual `Plan: X to add, Y to change, Z to destroy.` summary

Quick scan command:

```bash
grep -nE '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|BEGIN .*PRIVATE KEY|AccountKey=|SharedAccessSignature=' \
  code/azure-platform-infra/docs/evidence/dev-terraform-plan.txt \
  || echo "No UUIDs or secret patterns detected."
```
