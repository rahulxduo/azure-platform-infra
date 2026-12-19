# Troubleshooting Guide

## 1. OIDC Login Fails (`AADSTS700213: No matching federated identity record found`)

**Cause:** The GitHub token `sub` claim does not match the Entra ID federated identity credential.

**Check:**
- Ensure the federated credential is attached to **Repo 2** (`app-team-infra-pipeline`), *not* Repo 1, for `terraform-deploy.yml`.
- Verify the exact subject format when using GitHub Environments:
  - `repo:<ORG>/app-team-infra-pipeline:environment:dev`
  - `repo:<ORG>/app-team-infra-pipeline:environment:prod-plan`
  - `repo:<ORG>/app-team-infra-pipeline:environment:prod`
- Note GitHub repo/org names are case-sensitive in Entra federated credential checks.
- For `terraform-destroy.yml` (executed inside Repo 1), configure a credential for `repo:<ORG>/azure-platform-infra:environment:dev`.

## 2. `secrets.AZURE_CLIENT_ID` Is Empty Inside Reusable Workflow

**Cause:** Explicit `secrets:` forwarding in a caller `uses:` job cannot resolve GitHub **Environment** secrets because caller jobs cannot specify `environment:`.

**Fix:** Keep `secrets: inherit` in Repo 2's `.github/workflows/pipeline.yaml` (and confirm Repo 1 & Repo 2 belong to the same org/user account, or pass repo-level secrets).

## 3. `platform_repository` Validation Error

**Cause:** Placeholder `<YOUR_GITHUB_ORG_OR_USER>/azure-platform-infra` was not replaced yet.

**Fix:** Update `DEFAULT_PLATFORM_REPO` in `.github/workflows/terraform-deploy.yml` and `config_repository` in `.github/workflows/terraform-destroy.yml`, and update `uses:` in Repo 2's `.github/workflows/pipeline.yaml`.

## 4. `terraform init` Fails with `AuthorizationPermissionMismatch` on State Backend

**Cause:** Backend uses `use_azuread_auth = true`, so the OIDC identity needs Azure RBAC data-plane permissions on the state Storage Account (not just `Contributor`).

**Fix:** Assign `Storage Blob Data Contributor` on the state Storage Account (or container) to the deployment service principal. RBAC propagation can take 1–5 minutes.

## 5. `Error acquiring the state lock`

**Cause:** A previous Terraform run terminated abruptly or another run is active.

**Fix:**
- First confirm no GitHub Actions run is actively running for the same environment (`concurrency` normally prevents this).
- Only after confirming the lock is stale, check/break the blob lease in Azure Portal or with `az storage blob lease break`, or run `terraform force-unlock <LOCK_ID>` locally.

## 6. Storage Account Name Already Taken (`StorageAccountAlreadyTaken`)

**Cause:** Azure Storage Account names must be globally unique across all of Azure (3–24 lowercase alphanumeric).

**Fix:** Update `storage_account_prefix` in Repo 2's `configs/dev.tfvars` / `configs/prod.tfvars` to a unique 3–12 character lowercase alphanumeric value.

## 7. VM Size Unavailable (`SkuNotAvailable`) or Image Error

**Cause:** Some regions/subscriptions restrict specific burstable SKUs (`Standard_B1s`) in certain availability zones or subscriptions.

**Fix:** Run:
```bash
az vm list-skus --location eastus --size Standard_B --output table
```
Then pick an available small SKU (e.g., `Standard_B1s`, `Standard_B2s`, or `Standard_B2ats_v2`) in `configs/dev.tfvars`.

## 8. `ssh_public_key` Validation Failure

**Cause:** The placeholder key in `configs/*.tfvars` must be replaced with your real OpenSSH public key (`cat ~/.ssh/id_ed25519.pub`).

**Fix:** Generate a key pair locally with `ssh-keygen -t ed25519 -C "azure-demo"` and paste only the `.pub` contents (never the private key!).

## 9. `terraform fmt -check` or `terraform-docs` Fails in CI

**Fix:** Run locally from the Repo 1 root:
```bash
terraform fmt -recursive
terraform-docs -c .terraform-docs.yml modules/azure-vnet
```

## 10. `prod` Plan Job Does Not Run / Waits Unexpectedly

**Fix:** Verify the `prod-plan` GitHub Environment exists in Repo 2 **without** required reviewers and with the read-only `prod-plan` OIDC identity configured. Only the `prod` Environment (used by the `apply` job) should require reviewer approval.

## 11. Local Validation Reports Missing CLI Tools

If `terraform`, `tflint`, `trivy`, or `terraform-docs` are not installed locally, run `./scripts/validate.sh` after installing Terraform (macOS: `brew install hashicorp/tap/terraform tflint trivy terraform-docs`), or let `.github/workflows/module-ci.yml` execute all checks on a GitHub Pull Request.
