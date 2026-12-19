# Security Architecture & Controls

## 1. Identity & Access Management (OIDC)

- **Zero static secrets**: Authentication uses GitHub Actions OIDC (`azure/login@v2`) with Microsoft Entra ID federated credentials. No Azure client secrets or service principal passwords are created or stored.
- **Scoped trust model**: Because Repo 2 (`app-team-infra-pipeline`) calls Repo 1's reusable workflow (`workflow_call`), the OIDC token's `repository` claim identifies Repo 2. Trust is strictly scoped using the Environment subject format:
  - `repo:<ORG>/app-team-infra-pipeline:environment:dev`
  - `repo:<ORG>/app-team-infra-pipeline:environment:prod-plan`
  - `repo:<ORG>/app-team-infra-pipeline:environment:prod`
- **No Owner role**: Avoid subscription-wide `Owner`. Use `Contributor` (or narrower custom role) scoped to the target Resource Group / subscription plus `Storage Blob Data Contributor` scoped to the remote state Storage Account. Note that `azurerm_role_assignment` is not created by these workflows, so `User Access Administrator` is not required.
- **Separate identities per environment**: Compromising `dev` cannot deploy to `prod` or read/write `prod/terraform.tfstate` (when state containers/accounts are separated).

## 2. Network Security

- NSG is **enabled by default** in both `dev` and `prod` (and `prod` rejects `enable_nsg = false` via variable validation).
- **No public SSH by default**: `allowed_ssh_cidrs` defaults to `[]`, so no inbound TCP/22 rule is generated unless explicitly provided.
- **Public CIDR ban**: `modules/azure-vnet/variables.tf` rejects `0.0.0.0/0` and `::/0` at validate/plan time.
- **No Public IP attached to the Linux VM**: Compute sits strictly on a private RFC 1918 subnet (`10.10.1.0/24` in dev, `10.20.1.0/24` in prod).
- Reliance on Azure's default `DenyAllInBound` NSG rule (priority 65500) ensures unpermitted inbound traffic is dropped without accidentally overriding Azure's `AllowVnetInBound` rule.

## 3. Compute Security (Linux VM)

- `disable_password_authentication = true` enforced.
- SSH public-key authentication only (`ssh_public_key` validated as OpenSSH format).
- Non-reserved admin username validated (`root`, `admin`, `administrator` blocked).
- Ubuntu 24.04 LTS (`Canonical / ubuntu-24_04-lts / server`) patched baseline.

## 4. Storage Security

- `allow_nested_items_to_be_public = false` (anonymous blob access disabled at account level).
- `container_access_type = "private"` on the `app-data` container.
- `https_traffic_only_enabled = true` (AzureRM 4.x attribute enforcing HTTPS-only transport).
- `min_tls_version = "TLS1_2"`.
- `default_to_oauth_authentication = true` (encourages Entra ID RBAC over shared keys).
- Soft delete enabled (7 days in dev; 30 days + blob versioning + container soft delete in prod).
- No Storage Account access keys are exported in Terraform outputs.

## 5. GitHub Actions Workflow Security

- **Least-privilege permissions**: Top-level `permissions: {}`; job-level `contents: read` and `id-token: write` only where Azure login occurs.
- **No shell injection**: Every workflow input is passed through `env:` variables and validated against strict allowlists/regexes before use. Zero `${{ inputs.* }}` interpolation appears inside `run:` shell commands.
- **Explicit platform checkout**: `terraform-deploy.yml` validates an explicit `platform_repository` value instead of trusting `github.action_repository` inside `workflow_call`.
- **Path traversal & cross-env guard**: `tfvars_path` must match `^configs/[A-Za-z0-9._-]+\.tfvars$`, reject `..`, and match the target `environment`.
- **PR plan-only enforcement**: `apply` is blocked on `pull_request` events and restricted to `refs/heads/main` or `refs/tags/*`.
- **State locking & concurrency**: `concurrency: { group: terraform-<env>, cancel-in-progress: false }` prevents concurrent applies from racing or leaving stale locks.
- **Artifact hygiene**: Raw binary `tfplan` files (which contain unredacted state/variable values) are **never** uploaded as artifacts and are deleted in `if: always()` cleanup steps. Only redacted `terraform show -no-color tfplan` text summaries are uploaded with `retention-days: 7`.
- **Pinning guidance**: Production callers should pin `uses:` and `infra_ref` to immutable tags (`@v1.0.0`) or full commit SHAs. Actions use major tags (`@v4`, `@v3`, `@v2`) for readability in this demo; pin them to full 40-char commit SHAs in regulated enterprise environments.

## 6. Remote State Protection

- State files (`*.tfstate`, `*.tfstate.*`) and binary plans (`*.tfplan`, `tfplan`) are excluded via `.gitignore`.
- Backend uses `use_azuread_auth = true` (no Storage Account keys).
- Separate state keys (`dev/terraform.tfstate`, `prod/terraform.tfstate`) prevent cross-environment state corruption.

## 7. Production Hardening Roadmap (Enterprise)

1. Move `prod` into a dedicated Azure Subscription under an Enterprise Landing Zone Management Group hierarchy.
2. Separate Storage Accounts for `dev` and `prod` remote state with resource locks (`CanNotDelete`).
3. Set `public_network_access_enabled = false` and `shared_access_key_enabled = false` on application Storage Accounts, accessed via Azure Private Endpoints and self-hosted runners.
4. Enable Azure Bastion (Developer/Basic SKU or shared hub Bastion) or Microsoft Entra ID SSH login + Defender for Cloud JIT VM access for operator access.
5. Enable Host Encryption (`encryption_at_host_enabled = true`) and Customer-Managed Keys (CMK) via Azure Key Vault where compliance requires it.
6. Enforce mandatory tags, allowed locations, TLS 1.2, and public blob bans centrally using **Azure Policy**.
7. Enable GitHub private repository access for Repo 1, `CODEOWNERS`, branch protection, secret scanning, push protection, and full SHA pinning for all third-party GitHub Actions.
8. Add automated drift detection (scheduled `terraform plan -detailed-exitcode`) with alerting.
