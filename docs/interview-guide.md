# Interview Guide — Two-Repository Platform Engineering Model

## 1. Concise Architecture Summary (30 Seconds)

> "I implemented a two-repository platform engineering model backed by a GitHub Actions reusable workflow. `azure-platform-infra` is owned by the platform team and holds 100% of the Terraform modules, environment root modules, tests, security scanning, and deployment/destroy workflows. `app-team-infra-pipeline` is intentionally thin: application engineers only manage `dev.tfvars`, `prod.tfvars`, and a small `pipeline.yaml` caller with zero Terraform CLI commands, zero provider config, and zero Azure login steps. Authentication uses passwordless GitHub OIDC scoped per environment, remote state lives in Azure Blob Storage with separate state keys for dev and prod, PRs are strictly plan-only, and production applies are gated by GitHub Environment required reviewers."

## 2. Five-Minute Technical Walkthrough

1. **Problem & Separation of Concerns (45s)**
   - Show the two-repo split: `azure-platform-infra` vs `app-team-infra-pipeline`.
   - Highlight the honest nuance: moving execution into Repo 1 removes `.tf` files from Repo 2, though Repo 2's Actions logs remain visible to readers — in enterprise, Repo 1 is private, version-tagged (`@v1.0.0`), and protected by CODEOWNERS.
2. **Reusable VNet Module (`modules/azure-vnet`) (60s)**
   - Parameterized `address_space`, `subnets` (`for_each`), optional `enable_nsg` (`count`), `allowed_ssh_cidrs` (rejects `0.0.0.0/0` & `::/0`), `additional_security_rules`, mandatory tag validation.
   - Outputs `vnet_id`, `vnet_name`, `subnet_ids`, `nsg_id` to eliminate hardcoded IDs downstream.
   - Native `terraform test` using `mock_provider "azurerm" {}` (8 assertions, zero Azure spend) + `terraform-docs` automation.
3. **Environment Root Modules (`dev` & `prod`) (60s)**
   - Shared naming convention & merged mandatory tags in `locals.tf` (no repetition).
   - Separate state keys (`dev/terraform.tfstate`, `prod/terraform.tfstate`) with `use_azuread_auth = true`.
   - Separate CIDRs (`10.10.0.0/16` vs `10.20.0.0/16`), environment-locked validation (`environment == "dev"` / `"prod"`), stronger prod defaults (`ZRS`, versioning, 30-day soft delete, `StandardSSD_LRS`, mandatory NSG).
   - Cost-conscious dev: `Standard_B1s`, `Standard_LRS`, no Public IP, no Bastion, no NAT Gateway, no LB.
4. **CI/CD & Reusable Workflow (75s)**
   - `module-ci.yml`: `fmt`, `validate`, `terraform test`, `tflint`, Trivy, `terraform-docs`.
   - `terraform-deploy.yml`: strict input validation via `env:` (no shell injection), explicit `platform_repository` (never trusts `github.action_repository`), PR plan-only, redacted plan summary artifact (never uploads raw binary `tfplan`), `concurrency` lock safety (`cancel-in-progress: false`), re-plan inside `apply` after approval wait.
   - `terraform-destroy.yml`: manual-only with typed confirmation (`DESTROY-dev` / `DESTROY-prod`) and extra `ALLOW_PROD_DESTROY` guard for prod.
5. **Security & Enterprise Roadmap (60s)**
   - OIDC federated credentials scoped to Repo 2 + GitHub Environments (`dev`, `prod-plan`, `prod`).
   - Mention why `secrets: inherit` is used (caller `uses:` jobs can't bind an `environment:`).
   - Walk through subscription separation, Private Endpoints, Bastion/JIT, Azure Policy, and SHA-pinned actions for enterprise scale.

## 3. Key Design Decisions & Trade-Offs

| Decision | Why Chosen | Trade-Off / Alternative |
| --- | --- | --- |
| **Two repos + `workflow_call`** | Clean platform/app boundary, reusable DRY workflow, zero duplicated TF commands | Cross-repo ref management; slightly more initial OIDC setup than a monorepo |
| **Resource Groups for demo** | Simple lifecycle grouping, low overhead on one personal subscription | Weaker isolation than separate Azure subscriptions (recommended for enterprise prod) |
| **OIDC instead of client secrets** | Short-lived tokens, no secret rotation or leak risk | Requires configuring Entra federated credentials with exact `sub` claims |
| **Remote Blob backend (`use_azuread_auth = true`)** | Team collaboration, state locking, versioning, no shared storage keys | Requires one-time CLI bootstrap to avoid circular dependency |
| **No public IP / no Bastion in dev** | Zero unnecessary exposure and minimal cost | Requires VPN/Bastion/JIT/Serial Console when interactive shell access is later needed |
| **Re-plan after approval in `apply`** | Prevents applying stale plans and avoids uploading binary `tfplan` artifacts | Slightly longer apply job runtime (~20–30s extra) |
| **Separate `prod-plan` vs `prod` env** | PR plans run immediately with read-only identity while `prod` apply still waits for approval | One extra GitHub Environment & federated credential to configure |
| **Native `terraform test` (mocked)** | Fast, free, runs on every PR with zero Azure credentials | Tests configuration logic, not live Azure API behavior (add ephemeral integration tests later) |

## 4. Likely Interviewer Questions & Strong Answers

**Q: Why wouldn't you just use one repository?**
> For a single small team, a monorepo is simpler. The two-repository model is a good fit for a platform engineering operating model: the platform team owns Terraform modules, security guardrails, and CI/CD execution, while multiple application teams consume versioned infrastructure through small parameter files without needing Terraform expertise.

**Q: Why use Resource Groups here instead of Subscriptions — and when would you switch?**
> In a personal Azure subscription or lightweight demo, Resource Groups give lifecycle grouping, RBAC boundaries, and easy teardown with zero multi-subscription overhead. In enterprise production, I switch to separate Azure Subscriptions under Management Groups (Azure Landing Zone pattern) for strict IAM, quota, policy, billing, and blast-radius isolation. This repo is already structured for that switch because `dev` and `prod` have separate root modules, CIDRs, state keys, and GitHub Environments.

**Q: How do you enforce tagging so teams don't forget it?**
> Three layers: (1) `locals.tf` merges mandatory tags automatically so engineers don't repeat them; (2) `modules/azure-vnet/variables.tf` validates all 5 mandatory tag keys at plan time; (3) in Azure itself, **Azure Policy** (`Deny` or `Modify`/`Inherit` effects) enforces tags even if someone deploys outside Terraform.

**Q: Why did you avoid `github.action_repository` inside the reusable workflow?**
> In GitHub Actions `workflow_call` reusable workflows, `github.repository` reflects the *caller* repo (Repo 2), and `github.action_repository` is not reliably populated for checking out the reusable workflow's own repository. Using an explicit, regex-validated `platform_repository` avoids fragile context assumptions and checkout failures.

**Q: Why do you NOT upload the binary `tfplan` as a GitHub Actions artifact?**
> Binary `tfplan` files contain unredacted variable and state values in plaintext. In a public or broadly readable repository, uploading `tfplan` risks leaking sensitive data. Instead, I upload the human-readable `terraform show -no-color tfplan` output (where Terraform masks `sensitive = true` values), delete the binary plan in `if: always()`, and re-plan immediately before apply after approval.

**Q: Why `cancel-in-progress: false` in the concurrency block?**
> Cancelling an in-progress `terraform apply` mid-flight can leave Azure resources partially created, corrupt state tracking, or leave a stale blob lease lock. Queuing subsequent runs protects state integrity.

**Q: How would you handle drift in production?**
> Schedule a read-only nightly workflow running `terraform plan -detailed-exitcode`. Exit code `2` indicates drift and triggers an alert (Slack/Teams/GitHub issue) for the platform team to either revert the manual portal change or codify it via PR.

**Q: What happens if two engineers edit the module and `prod` breaks?**
> Production pins both the workflow `uses:` ref and `infra_ref` to an immutable release tag (e.g., `@v1.0.0`) or commit SHA. Module PRs must pass `module-ci.yml` (`fmt`, `validate`, `terraform test`, `tflint`, Trivy, `terraform-docs`), and changes roll out to `dev` first before promoting the version tag in `prod`.

**Q: If a resource exists outside Terraform (like the state Storage Account), how do you manage it?**
> Remote state backend infrastructure is bootstrapped once via Azure CLI (or a separate local-state bootstrap module) to avoid circular dependency. It should have blob versioning, soft delete, `use_azuread_auth = true`, and a `CanNotDelete` resource lock in production.

**Q: What would you improve next if given two more weeks?**
> Add an ephemeral integration test pipeline (real Azure deploy → Terratest/verification → automatic destroy), Azure Policy-as-Code definitions, pre-commit hooks, Renovate/Dependabot for provider and Action SHA updates, checkov/infracost PR comments, and a shared hub VNet with Private Endpoints + Bastion + Log Analytics.
