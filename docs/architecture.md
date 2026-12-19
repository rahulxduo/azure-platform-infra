# Architecture Overview — Two-Repository Platform Engineering Model

## 1. Assignment Objectives

This solution satisfies the Azure DevOps Technical Challenge by delivering:

- A reusable, validated, tested, and documented Azure VNet Terraform module (`modules/azure-vnet`).
- Isolated `dev` and `prod` environments deploying a Resource Group, VNet, subnet(s), optional NSG, Linux VM (key-only SSH, no public IP), Storage Account, and private Blob container.
- Automated CI/CD using GitHub Actions with OIDC authentication, remote Azure Blob state, redacted plan evidence, and approval gates for production.
- Secure, cost-conscious defaults suitable for a personal Azure account demo with a clear enterprise hardening roadmap.

## 2. Why Two Repositories + Reusable Workflow?

In this model, responsibilities are cleanly split across two independent Git repositories:

| Responsibility | Repo 1: `azure-platform-infra` | Repo 2: `app-team-infra-pipeline` |
| --- | --- | --- |
| Owner | Platform / Infrastructure Engineering | Application Engineering Team |
| Contents | Modules, root environments, backend/provider config, tests, scripts, docs, CI/CD workflows | `configs/dev.tfvars`, `configs/prod.tfvars`, thin `pipeline.yaml`, README |
| Terraform execution | Yes (`terraform-deploy.yml`, `terraform-destroy.yml`, `module-ci.yml`) | No |
| Azure login / OIDC steps | Yes | No |
| Change cadence | Versioned releases (`v1.0.0`, `v1.1.0`, ...) | Frequent parameter tweaks (`vm_size`, CIDRs, tags) |

**Key benefits:**

1. **DRY & standardized execution**: One reusable workflow defines formatting, validation, planning, artifact upload, concurrency locking, and approval rules for every consuming app team.
2. **Reduced cognitive load**: App engineers only edit simple `.tfvars` files and trigger `pipeline.yaml` — they do not need to write HCL or manage Terraform providers.
3. **Centralized governance**: Platform engineers enforce mandatory tags, block `0.0.0.0/0` SSH rules, enforce HTTPS/TLS 1.2/private blobs, and control production releases via Git tags.
4. **Honest visibility note**: Moving Terraform logic into Repo 1 removes `.tf` files from Repo 2, *not* workflow run logs. Anyone with read access to Repo 2's Actions runs can inspect plan summaries. In enterprise deployments, Repo 1 is kept private with CODEOWNERS, branch protection, and immutable tag/SHA pinning.

## 3. End-to-End Execution Flow

```mermaid
sequenceDiagram
  actor Dev as App Engineer
  participant R2 as Repo 2 (app-team-infra-pipeline)
  participant WF as Repo 1 Reusable Workflow (terraform-deploy.yml)
  participant R1 as Repo 1 (azure-platform-infra)
  participant AAD as Microsoft Entra ID (OIDC)
  participant AZ as Azure & Blob State

  Dev->>R2: PR / push / workflow_dispatch (env, operation)
  R2->>WF: uses: azure-platform-infra/.github/workflows/terraform-deploy.yml@ref
  WF->>WF: Validate inputs (env, op, tfvars path, repo, ref)
  WF->>R1: Checkout platform Terraform code (explicit platform_repo)
  WF->>R2: Checkout caller config repo (github.repository @ github.sha)
  WF->>AAD: Request short-lived OIDC token (sub = caller repo + env)
  AAD-->>WF: Federated access token
  WF->>AZ: terraform init (remote state dev/ or prod/) + validate + plan
  WF-->>R2: Upload redacted plan summary + step summary
  alt operation == apply && non-PR && trusted ref
    Note over WF,R2: prod job pauses for GitHub Environment Required Reviewers
    WF->>AZ: Re-plan after approval & terraform apply
  end
```

## 4. Environment Isolation: Resource Groups vs. Subscriptions

| Aspect | Lightweight Demo (Current) | Enterprise Production Target |
| --- | --- | --- |
| Isolation boundary | Separate Resource Groups (`rg-ordersvc-dev-eus`, `rg-ordersvc-prod-eus`) | Separate Azure Subscriptions inside Management Groups |
| Blast radius | RBAC & delete lock scoped per RG | Full subscription boundary (quotas, policies, billing, IAM) |
| Remote state | Same Storage Account, separate keys (`dev/terraform.tfstate`, `prod/terraform.tfstate`) | Separate Storage Accounts in separate subscriptions (or dedicated platform state sub) |
| Network CIDRs | `10.10.0.0/16` (dev) vs `10.20.0.0/16` (prod) | Non-overlapping hub-spoke VNets with private connectivity |
| Compute/Storage defaults | `Standard_B1s`, `Standard_LRS`, 7-day soft delete | `Standard_B2s` (or workload-sized), `ZRS`, versioning + 30-day soft delete |

**Why Resource Groups here?** For a personal Azure subscription and technical challenge demo, Resource Groups provide clear lifecycle grouping, naming separation, cost tagging, and easy cleanup without the overhead of managing multiple subscriptions or Enterprise Agreement enrollment.

**Migration path to separate subscriptions:** Both `environments/dev` and `environments/prod` already have independent root modules, independent `backend.tf` state keys, non-overlapping CIDRs, and separate GitHub Environments. Migrating `prod` to its own subscription only requires updating the `prod` GitHub Environment secrets (`AZURE_SUBSCRIPTION_ID`, `AZURE_CLIENT_ID`, and `TF_STATE_*`).

## 5. Resource Naming & Tagging Standard

Naming follows Microsoft Cloud Adoption Framework conventions:

- Pattern: `<resource-type>-<project>-<env>-<region_short>[-<instance>]`
- Examples (for `ordersvc`, `dev`, `eastus`/`eus`):
  - Resource Group: `rg-ordersvc-dev-eus`
  - Virtual Network: `vnet-ordersvc-dev-eus`
  - Network Security Group: `vnet-ordersvc-dev-eus-nsg`
  - NIC: `nic-ordersvc-dev-eus-01`
  - Linux VM: `vm-ordersvc-dev-eus-01`
  - Storage Account (3–24 lowercase alphanumeric only): `ordsvcdeveusst`
  - Blob Container: `app-data`

Mandatory tags merged automatically in `locals.tf` and enforced inside `modules/azure-vnet/variables.tf`:

- `Environment` (`dev` / `prod`)
- `Project` (`ordersvc`)
- `Owner` (`checkout-team`)
- `ManagedBy` (`Terraform`)
- `Region` (`eastus`)

## 6. Reusable Module Design (`modules/azure-vnet`)

- Uses `for_each` for subnets and NSG-subnet associations so adding/removing a subnet never triggers unnecessary replacements across unrelated subnets.
- Uses `count = var.enable_nsg ? 1 : 0` to make NSGs cleanly toggleable.
- Blocks `0.0.0.0/0` and `::/0` in `allowed_ssh_cidrs` via variable validation.
- Supports `additional_security_rules` and per-subnet `service_endpoints` without forcing callers to supply unused options.
- Exposes `vnet_id`, `vnet_name`, `subnet_ids`, and `nsg_id` so downstream compute/storage modules never hardcode resource IDs.

## 7. Branch & Release Strategy

- **Repo 1 (`azure-platform-infra`)**:
  - Feature branches open PRs → `module-ci.yml` runs `fmt`, `validate`, `terraform test`, `tflint`, Trivy, and `terraform-docs`.
  - Merging to `main` validates module changes; stable releases are tagged with semantic versions (`v1.0.0`, `v1.1.0`).
  - Dev callers may track `@main` (or a pre-release tag); **production callers pin to immutable tags (`@v1.0.0`) or commit SHAs** both in `pipeline.yaml`'s `uses:` line and in `infra_ref`.
- **Repo 2 (`app-team-infra-pipeline`)**:
  - PRs touching `configs/**` trigger **plan-only** execution via `pipeline.yaml`.
  - Merges to `main` trigger **plan-only** by default (safe behavior).
  - Applies are triggered intentionally via `workflow_dispatch` with `operation: apply`, and `prod` pauses at the GitHub Environment approval gate.

## 8. Cost Optimisation

Resources intentionally **excluded** by default to minimize personal subscription spend:

- Public IP addresses (none attached to VM)
- Azure Bastion
- NAT Gateway
- Load Balancer / Application Gateway
- Log Analytics Workspace / heavy diagnostic sinks

Defaults use `Standard_B1s` (dev) and `Standard_LRS` storage/OS disk in `eastus`. Actual billing depends on subscription tier, region, runtime hours, and storage consumption. Run `.github/workflows/terraform-destroy.yml` after testing.
