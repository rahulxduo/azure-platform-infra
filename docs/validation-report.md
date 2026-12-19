# Validation Report — `azure-platform-infra`

- **Timestamp (UTC):** `2026-12-19T05:34:09Z`
- **Host OS:** macOS `27.3` (Build `26C62`)
- **Workspace:** `code/azure-platform-infra`
- **Scope:** Module documentation (`modules/azure-vnet/README.md`) and safe local Terraform/QA validation.
- **Safety guarantee:** `terraform apply` and `terraform destroy` were **not** executed. No Azure resources were created or modified. No infrastructure logic was changed.

## 1. Tool Availability Check

| Tool | Status | Actual Output |
| --- | --- | --- |
| `terraform` | BLOCKED | `NOT FOUND` (`command not found`) |
| `terraform-docs` | BLOCKED | `NOT FOUND` (`command not found`) |
| `tflint` | BLOCKED | `NOT FOUND` (`command not found`) |
| `trivy` | BLOCKED | `NOT FOUND` (`command not found`) |
| `checkov` | BLOCKED | `NOT FOUND` (`command not found`) |
| `tfsec` | BLOCKED | `NOT FOUND` (`command not found`) |

## 2. Validation Command Results

| # | Command | Execution Location | Status | Exit Code | Actual Result / Error | Corrective Action |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `terraform fmt -check -recursive` | `code/azure-platform-infra` | BLOCKED | `127` | `zsh: command not found: terraform` | Install Terraform `>= 1.7.0` locally or run `.github/workflows/module-ci.yml` on GitHub |
| 2 | `terraform init -backend=false` | `modules/azure-vnet` | BLOCKED | `127` | `zsh: command not found: terraform` | Install Terraform `>= 1.7.0` and re-run |
| 3 | `terraform validate` | `modules/azure-vnet` | BLOCKED | `127` | `zsh: command not found: terraform` | Install Terraform `>= 1.7.0` and re-run after `init -backend=false` |
| 4 | `terraform init -backend=false` | `environments/dev` | BLOCKED | `127` | `zsh: command not found: terraform` | Install Terraform `>= 1.7.0` and re-run |
| 5 | `terraform validate` | `environments/dev` | BLOCKED | `127` | `zsh: command not found: terraform` | Install Terraform `>= 1.7.0` and re-run after `init -backend=false` |
| 6 | `terraform init -backend=false` | `environments/prod` | BLOCKED | `127` | `zsh: command not found: terraform` | Install Terraform `>= 1.7.0` and re-run |
| 7 | `terraform validate` | `environments/prod` | BLOCKED | `127` | `zsh: command not found: terraform` | Install Terraform `>= 1.7.0` and re-run after `init -backend=false` |
| 8 | `terraform test` | `modules/azure-vnet` | BLOCKED | `127` | `zsh: command not found: terraform` | Install Terraform `>= 1.7.0` (needed for `mock_provider`) and re-run |
| 9 | `tflint --version` | `code/azure-platform-infra` | BLOCKED | `127` | `zsh: command not found: tflint` | Install `tflint` locally or rely on `.github/workflows/module-ci.yml` |
| 10 | `trivy --version` | `code/azure-platform-infra` | BLOCKED | `127` | `zsh: command not found: trivy` | Install `trivy` locally or rely on `.github/workflows/module-ci.yml` |
| 11 | `checkov --version` | `code/azure-platform-infra` | BLOCKED | `127` | `zsh: command not found: checkov` | Optional; Trivy is configured as the CI IaC scanner in `module-ci.yml` |
| 12 | `tfsec --version` | `code/azure-platform-infra` | BLOCKED | `127` | `zsh: command not found: tfsec` | Optional; Trivy supersedes `tfsec` and is used in `module-ci.yml` |
| 13 | `terraform-docs --version` | `code/azure-platform-infra` | BLOCKED | `127` | `zsh: command not found: terraform-docs` | Install `terraform-docs` and run `terraform-docs -c .terraform-docs.yml modules/azure-vnet` |
| 14 | `./scripts/validate.sh` | `code/azure-platform-infra` | FAIL (missing prerequisite) | `1` | Correctly detected missing `terraform`, skipped optional tools, exited `1` | Install Terraform `>= 1.7.0` and re-run `./scripts/validate.sh` |

## 3. Supplemental Static Checks Executed (Non-Terraform)

These checks do **not** replace `terraform validate`, `terraform test`, `tflint`, or `trivy`, and are recorded separately for transparency.

| Check | Execution Location | Status | Exit Code | Actual Result |
| --- | --- | --- | --- | --- |
| `bash -n scripts/validate.sh` | `code/azure-platform-infra` | PASS | `0` | Valid shell syntax |
| Python delimiter balance check across all `.tf` and `.hcl` files | `code/azure-platform-infra` | PASS | `0` | `PASS: All 17 .tf/.hcl files have balanced {}, [], and ()` |

## 4. Actual `./scripts/validate.sh` Output

```text
==> Running local validation for azure-platform-infra
   Repository root: code/azure-platform-infra

--- Checking tools ---
[MISSING] terraform is not installed.
[SKIP] tflint is not installed (optional locally; runs in GitHub Actions CI).
[SKIP] trivy is not installed (optional locally; runs in GitHub Actions CI).
[SKIP] terraform-docs is not installed (optional locally; runs in GitHub Actions CI).

Required tool 'terraform' is missing. Install Terraform >= 1.7.0 and re-run this script.
```

## 5. Issues & QA Observations Discovered

1. **Environment blocker (local tooling):** None of `terraform`, `terraform-docs`, `tflint`, `trivy`, `checkov`, or `tfsec` are installed on the local workstation, so all Terraform CLI, lint, security scan, and `terraform-docs` checks could not execute locally.
2. **Manual `terraform-docs` block:** Because `terraform-docs` is unavailable locally, the `<!-- BEGIN_TF_DOCS -->` block in `modules/azure-vnet/README.md` was updated directly from `versions.tf`, `main.tf`, `variables.tf`, and `outputs.tf`. Exact whitespace/formatting may differ slightly from `terraform-docs`'s auto-generated output and should be regenerated with `terraform-docs -c .terraform-docs.yml modules/azure-vnet` before enforcing `--output-check` in CI.
3. **Minor static design observations (no defects modified):**
   - In `modules/azure-vnet/main.tf`, when `allowed_ssh_cidrs` is non-empty, `Allow-SSH-Inbound` uses hardcoded `priority = 100`. Callers passing `additional_security_rules` must avoid reusing priority `100` (Inbound) or rule name `"Allow-SSH-Inbound"`; otherwise Azure rejects the duplicate rule at apply time. (Documented in `modules/azure-vnet/README.md`.)
   - No `.tflint.hcl` configuration file exists yet; `module-ci.yml` runs `tflint --init` / `tflint --recursive` using TFLint's default ruleset. Consider adding `.tflint.hcl` with `tflint-ruleset-azurerm` later for deeper Azure-specific linting.
   - `modules/azure-vnet/README.md` previously omitted explicit numbered sections for `Terraform Requirements`, `Provider Requirements`, `Azure Resources Created`, `Optional NSG Configuration`, and `Reuse Across Dev and Prod Environments` — resolved in this update.

## 6. Corrective Actions / Next Steps

1. Install required CLI tools locally (macOS example):
   ```bash
   brew install hashicorp/tap/terraform tflint trivy terraform-docs
   ```
2. Regenerate the `terraform-docs` block to guarantee exact CI parity:
   ```bash
   cd code/azure-platform-infra
   terraform-docs -c .terraform-docs.yml modules/azure-vnet
   ```
3. Re-run the full local validation suite:
   ```bash
   cd code/azure-platform-infra
   ./scripts/validate.sh
   ```
4. Update this report (or attach the GitHub Actions run URL from `.github/workflows/module-ci.yml`) with real `PASS`/`FAIL` outputs once executed.
