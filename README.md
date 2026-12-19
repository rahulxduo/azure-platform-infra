# azure-platform-infra

Platform-owned Azure infrastructure repository using the **Two-Repository Platform Engineering Model** with Terraform and GitHub Actions reusable workflows.

## 1. Project Overview and Objectives

This repository owns all Terraform definitions, reusable modules, environment root modules, remote state configuration, automated tests, and CI/CD execution logic for the Azure DevOps Technical Challenge.

**Objectives:**

- Provide a reusable, validated, tested, and documented Azure VNet Terraform module.
- Provision isolated `dev` and `prod` environments with consistent naming and mandatory tagging.
- Centralize Terraform execution inside a reusable GitHub Actions workflow (`workflow_call`).
- Authenticate securely with GitHub OIDC (no Azure client secrets) and remote Azure Blob state.
- Keep `dev` defaults cost-conscious and gate `prod` deployments behind explicit approvals.

## 2. Architecture Overview

`azure-platform-infra` (Repo 1) executes deployments on behalf of `app-team-infra-pipeline` (Repo 2). Repo 2 passes only environment parameters (`.tfvars`) and calls the reusable workflow in Repo 1.

```mermaid
flowchart LR
  subgraph Repo2["Repo 2: app-team-infra-pipeline"]
    TFVARS["configs/dev.tfvars & prod.tfvars"]
    CALLER[".github/workflows/pipeline.yaml"]
  end

  subgraph Repo1["Repo 1: azure-platform-infra"]
    WF[".github/workflows/terraform-deploy.yml"]
    MOD["modules/azure-vnet"]
    ENV["environments/dev & prod"]
  end

  subgraph Azure["Microsoft Azure"]
    OIDC["Entra ID OIDC"]
    STATE["Blob Remote State"]
    DEV["rg-ordersvc-dev-eus (10.10.0.0/16)"]
    PROD["rg-ordersvc-prod-eus (10.20.0.0/16)"]
  end

  CALLER -->|"workflow_call"| WF
  WF -->|"checkout"| TFVARS
  WF -->|"checkout"| ENV
  ENV --> MOD
  WF -->|"federated token"| OIDC
  WF -->|"init / plan / apply"| STATE
  STATE --> DEV
  STATE --> PROD
```

## 3. Why the Two-Repository Model Was Selected

- **Clear ownership boundary:** Platform engineers own Terraform modules, security controls, and pipeline execution; application engineers only edit `.tfvars` parameters.
- **No duplicated pipeline logic:** One reusable workflow enforces formatting, validation, planning, concurrency locking, and approval rules consistently across callers.
- **Thin caller repository:** Repo 2 contains no `.tf` files, no provider configuration, no Azure login steps, and no Terraform CLI commands.
- **Controlled evolution:** Platform releases can be version-tagged (for example, `v1.0.0`) so `prod` callers pin to immutable references while `dev` iterates safely.

> Note: Moving Terraform execution into Repo 1 hides `.tf` files from Repo 2, not Actions run logs. Readers of Repo 2 workflow runs can still view plan summaries.

## 4. Repository Folder Structure

```text
azure-platform-infra/
├── README.md
├── .gitignore
├── .terraform-docs.yml
├── .github/
│   └── workflows/
│       ├── module-ci.yml            # Module/env fmt, validate, test, tflint, Trivy, docs check
│       ├── terraform-deploy.yml     # Reusable workflow (workflow_call) for plan/apply
│       └── terraform-destroy.yml    # Controlled manual destroy workflow
├── modules/
│   └── azure-vnet/
│       ├── main.tf
│       ├── variables.tf
│       ├── outputs.tf
│       ├── versions.tf
│       ├── README.md
│       └── tests/
│           └── azure_vnet.tftest.hcl
├── environments/
│   ├── dev/                         # main.tf, variables.tf, locals.tf, outputs.tf, versions.tf, backend.tf
│   └── prod/                        # main.tf, variables.tf, locals.tf, outputs.tf, versions.tf, backend.tf
├── scripts/
│   └── validate.sh                  # Local validation helper
└── docs/
    ├── architecture.md
    ├── deployment-guide.md
    ├── security.md
    ├── troubleshooting.md
    └── interview-guide.md
```

## 5. Reusable Azure VNet Module

Located at `modules/azure-vnet/`, requiring Terraform `>= 1.7.0, < 2.0.0` and `hashicorp/azurerm ~> 4.0`.

- Creates an Azure Virtual Network, multiple subnets via `for_each`, an optional NSG (`count = var.enable_nsg ? 1 : 0`), and NSG-to-subnet associations.
- Supports optional per-subnet `service_endpoints`, `allowed_ssh_cidrs`, and `additional_security_rules`.
- Enforces Azure naming patterns, valid CIDRs, mandatory tags, and blocks `0.0.0.0/0` / `::/0` in `allowed_ssh_cidrs`.

```hcl
module "vnet" {
  source = "../../modules/azure-vnet"

  name                = local.vnet_name
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  address_space       = var.vnet_address_space
  subnets             = var.subnets
  enable_nsg          = var.enable_nsg
  allowed_ssh_cidrs   = var.allowed_ssh_cidrs
  tags                = local.common_tags
}
```

## 6. Azure Resources Provisioned

Each environment root (`environments/dev` and `environments/prod`) provisions:

| Resource | Terraform Resource | Naming Example (`dev`, `eastus`) |
| --- | --- | --- |
| Resource Group | `azurerm_resource_group` | `rg-ordersvc-dev-eus` |
| Virtual Network | `azurerm_virtual_network` | `vnet-ordersvc-dev-eus` |
| Subnet(s) | `azurerm_subnet` | `app-subnet` |
| Network Security Group | `azurerm_network_security_group` | `vnet-ordersvc-dev-eus-nsg` |
| NSG Association | `azurerm_subnet_network_security_group_association` | Per subnet when `enable_nsg = true` |
| Network Interface | `azurerm_network_interface` | `nic-ordersvc-dev-eus-01` |
| Linux Virtual Machine | `azurerm_linux_virtual_machine` | `vm-ordersvc-dev-eus-01` (Ubuntu 24.04 LTS, no public IP) |
| Storage Account | `azurerm_storage_account` | `ordsvcdeveusst` (3–24 lowercase alphanumeric) |
| Blob Container | `azurerm_storage_container` | `app-data` (`private`) |

All taggable resources receive merged `common_tags` from `locals.tf`: `Environment`, `Project`, `Owner`, `ManagedBy`, and `Region` (plus any custom `var.tags`).

## 7. Dev and Prod Environment Design

Both environments reuse `modules/azure-vnet` while staying isolated in separate root modules, CIDRs, state keys, and GitHub Environments.

| Setting | `dev` | `prod` |
| --- | --- | --- |
| State key | `dev/terraform.tfstate` | `prod/terraform.tfstate` |
| Default VNet CIDR | `10.10.0.0/16` (`10.10.1.0/24`) | `10.20.0.0/16` (`10.20.1.0/24`) |
| `environment` validation | Must equal `"dev"` | Must equal `"prod"` |
| `enable_nsg` | Default `true` (toggleable) | Required `true` (enforced by validation) |
| Default `vm_size` | `Standard_B1s` | `Standard_B2s` |
| OS disk SKU | `Standard_LRS` | `StandardSSD_LRS` |
| Storage replication | Default `LRS` | Default `ZRS` |
| Blob protection | 7-day soft delete | Versioning + 30-day blob & container soft delete |
| Deployment approval | No reviewer gate on `dev` | Required reviewers on `prod` Environment |

For this lightweight demo, environments are separated by **Resource Groups** in a single subscription. Because state keys, root modules, CIDRs, and OIDC identities are already split, migrating `prod` to a dedicated Azure subscription only requires updating the `prod` GitHub Environment secrets.

## 8. Terraform Module Inputs and Outputs

**Inputs (`modules/azure-vnet/variables.tf`):**

| Name | Type | Default | Required | Description |
| --- | --- | --- | --- | --- |
| `name` | `string` | — | Yes | VNet name (Azure naming regex validated) |
| `resource_group_name` | `string` | — | Yes | Target Resource Group name |
| `location` | `string` | — | Yes | Azure region (for example, `eastus`) |
| `address_space` | `list(string)` | — | Yes | Valid CIDR blocks for the VNet |
| `subnets` | `map(object(...))` | — | Yes | Subnets with `address_prefixes` and optional `service_endpoints` |
| `enable_nsg` | `bool` | `true` | No | Creates NSG and attaches it to all subnets |
| `allowed_ssh_cidrs` | `list(string)` | `[]` | No | Trusted CIDRs for TCP/22 (`0.0.0.0/0` and `::/0` rejected) |
| `additional_security_rules` | `map(object(...))` | `{}` | No | Optional custom NSG rules |
| `tags` | `map(string)` | — | Yes | Must include `Environment`, `Project`, `Owner`, `ManagedBy`, `Region` |

**Outputs (`modules/azure-vnet/outputs.tf`):**

| Name | Description |
| --- | --- |
| `vnet_id` | Resource ID of the created VNet |
| `vnet_name` | Name of the created VNet |
| `subnet_ids` | Map of subnet names to resource IDs |
| `nsg_id` | NSG resource ID when `enable_nsg = true`, otherwise `null` |

## 9. Security Considerations

- **Passwordless OIDC:** `azure/login@v2` uses Microsoft Entra ID federated credentials instead of client secrets. Because Repo 2 invokes `workflow_call`, federated subjects are scoped to Repo 2 environments (`dev`, `prod-plan`, `prod`).
- **Least-privilege permissions:** Top-level workflow `permissions: {}`; `id-token: write` and `contents: read` granted only to jobs that need them.
- **No public exposure by default:** VM has no public IP, password authentication is disabled (`disable_password_authentication = true`), SSH is key-only, and `allowed_ssh_cidrs` defaults to `[]`.
- **Hardened storage:** `https_traffic_only_enabled = true`, `allow_nested_items_to_be_public = false`, `min_tls_version = "TLS1_2"`, `default_to_oauth_authentication = true`, and private container access. No storage keys are exposed as outputs.
- **Workflow safety:** Inputs are passed via `env:` and validated before execution (no `${{ inputs.* }}` in shell commands), `tfvars_path` rejects path traversal and cross-environment mismatches, `apply` is blocked on pull requests, and raw binary `tfplan` files are never uploaded as artifacts.

See [docs/security.md](docs/security.md) for the enterprise hardening roadmap.

## 10. Terraform Remote State

Both environments use the `azurerm` backend with Entra ID authentication (`use_azuread_auth = true`) and separate blob keys:

- `environments/dev/backend.tf` → `key = "dev/terraform.tfstate"`
- `environments/prod/backend.tf` → `key = "prod/terraform.tfstate"`

`resource_group_name`, `storage_account_name`, and `container_name` are supplied via `-backend-config` at runtime so no account identifiers are hardcoded in Git. Bootstrap the state Storage Account once via Azure CLI before running pipelines to avoid circular dependencies (commands in [docs/deployment-guide.md](docs/deployment-guide.md)).

## 11. GitHub Actions Reusable Workflow

`.github/workflows/terraform-deploy.yml` exposes `on: workflow_call` with these inputs:

| Input | Required | Default | Description |
| --- | --- | --- | --- |
| `environment` | Yes | — | `dev` or `prod` |
| `tfvars_path` | Yes | — | Caller path matching `configs/<environment>.tfvars` |
| `infra_ref` | No | `main` | Platform repo branch, tag, or SHA (pin in `prod`) |
| `operation` | No | `plan` | `plan` or `apply` (`apply` rejected on PRs) |
| `platform_repository` | No | `""` | Explicit `owner/repo` overriding `DEFAULT_PLATFORM_REPO` |

Instead of relying on `github.action_repository` (which is unreliable inside `workflow_call`), the workflow validates an explicit `platform_repository` value before checking out Repo 1 and uses `github.repository` to check out Repo 2.

## 12. CI/CD Execution Flow

1. **`validate-inputs`** — Validates `environment`, `operation`, `tfvars_path`, `infra_ref`, explicit `platform_repository`, and branch/PR rules.
2. **`plan`** — Runs under `dev` or read-only `prod-plan` Environment; checks out both repos, runs `terraform fmt -check -recursive`, logs in via OIDC, initializes remote state, validates, generates a plan, posts a summary to `$GITHUB_STEP_SUMMARY`, uploads only the redacted `tfplan-summary-<env>-<run_id>` artifact (`retention-days: 7`), and deletes the binary `tfplan`.
3. **`apply`** — Runs only when `operation == 'apply'`, event is not `pull_request`, and ref is `refs/heads/main` or `refs/tags/*`. Binds the `dev` or `prod` GitHub Environment (`prod` pauses for required reviewers), re-plans after approval to avoid stale plans, applies, and deletes `tfplan`.

Concurrency is serialized per environment with `cancel-in-progress: false` to protect remote state integrity.

## 13. Prerequisites

- Azure subscription and Azure CLI (`az`) for one-time state backend and OIDC setup.
- GitHub repository hosting both `azure-platform-infra` and `app-team-infra-pipeline`.
- Terraform `>= 1.7.0` (required for `mock_provider` in `terraform test`).
- Optional local tools: `tflint`, `trivy`, and `terraform-docs` (also run automatically in `.github/workflows/module-ci.yml`).

## 14. Deployment Instructions

1. Bootstrap the remote state Storage Account and private `tfstate` container via Azure CLI.
2. Create Entra ID apps and federated identity credentials for Repo 2 environments (`dev`, `prod-plan`, `prod`) and grant least-privilege RBAC (plus a Repo 1 credential if using `terraform-destroy.yml`).
3. Confirm repository owner (`rahulxduo`) is set in:
   - `.github/workflows/terraform-deploy.yml` (`DEFAULT_PLATFORM_REPO`)
   - `.github/workflows/terraform-destroy.yml` (`config_repository` default)
   - Repo 2's `.github/workflows/pipeline.yaml` (`uses:` reference)
4. Configure `dev`, `prod-plan`, and `prod` Environments and secrets (`AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `TF_STATE_RESOURCE_GROUP`, `TF_STATE_STORAGE_ACCOUNT`, `TF_STATE_CONTAINER`) in Repo 2, with required reviewers enabled on `prod`.
5. Trigger plans/deployments from Repo 2.

Full step-by-step commands are documented in [docs/deployment-guide.md](docs/deployment-guide.md).

## 15. Validation and Testing

Run all safe local checks (creates no Azure resources):

```bash
./scripts/validate.sh
```

The script checks tool availability and executes `terraform fmt -check -recursive`, `terraform init -backend=false`, `terraform validate` (module, `dev`, `prod`), and `terraform test` (8 mocked unit tests in `modules/azure-vnet/tests/azure_vnet.tftest.hcl`), plus `tflint`, `trivy`, and `terraform-docs` when installed.

On pull requests and pushes to `main` touching Terraform or CI files, `.github/workflows/module-ci.yml` executes the same full pipeline automatically.

```bash
# Regenerate module README table after variable/output changes
terraform-docs -c .terraform-docs.yml modules/azure-vnet
```

## 16. Cost Optimisation

- **Lightweight `dev` defaults:** `Standard_B1s` VM, `Standard_LRS` storage and OS disk, `eastus` region.
- **Expensive services omitted by default:** No Public IP, Azure Bastion, NAT Gateway, Load Balancer, or Log Analytics Workspace.
- **No free-tier guarantee:** Billing depends on subscription type, credits, region, VM runtime, and storage usage. Destroy resources after testing.

## 17. Cleanup Instructions

1. In GitHub, open **Actions → Controlled Terraform Destroy → Run workflow** (`.github/workflows/terraform-destroy.yml`).
2. Select `environment: dev` and enter `DESTROY-dev` in `confirm_destroy`.
3. `prod` destruction is blocked unless repository variable `ALLOW_PROD_DESTROY` is set to `true`, `DESTROY-prod` is entered, and `prod` Environment reviewers approve.
4. The workflow runs `terraform plan -destroy -out=tfplan-destroy` and applies that exact destroy plan, then removes `tfplan-destroy`.
5. When finished with the entire project, delete the bootstrapped state Resource Group manually with `az group delete`.

## Additional Documentation

- [docs/architecture.md](docs/architecture.md) — Detailed architecture, isolation trade-offs, naming, and branching
- [docs/deployment-guide.md](docs/deployment-guide.md) — Backend bootstrap, Entra OIDC CLI setup, and GitHub Environment config
- [docs/security.md](docs/security.md) — Security controls and enterprise hardening roadmap
- [docs/troubleshooting.md](docs/troubleshooting.md) — Common OIDC, backend, SKU, and workflow fixes
- [docs/interview-guide.md](docs/interview-guide.md) — Walkthrough script, trade-offs, and Q&A
