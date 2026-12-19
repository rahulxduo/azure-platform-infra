# Azure Virtual Network Module (`modules/azure-vnet`)

## 1. Module Overview

Reusable Terraform module that provisions an Azure Virtual Network, one or more subnets (with optional service endpoints), an optional Network Security Group (NSG) with configurable rules, and NSG-to-subnet associations.

This module contains no hardcoded environment values and enforces Azure naming rules, CIDR validity, public-SSH restrictions, and mandatory governance tags via variable validation.

> **Note on `terraform-docs`:** `terraform-docs` was not installed in the local authoring environment, so the `<!-- BEGIN_TF_DOCS -->` block below was written directly from `versions.tf`, `main.tf`, `variables.tf`, and `outputs.tf`. Once `terraform-docs` is installed locally (or executed in `.github/workflows/module-ci.yml`), regenerate it with:
>
> ```bash
> terraform-docs -c ../../.terraform-docs.yml .
> ```

## 2. Terraform Requirements

Defined in `versions.tf`:

- `required_version = ">= 1.7.0, < 2.0.0"` (Terraform `>= 1.7.0` is required for `mock_provider` in `tests/azure_vnet.tftest.hcl`).

## 3. Provider Requirements

Defined in `versions.tf`:

- `hashicorp/azurerm` version constraint `~> 4.0`

## 4. Azure Resources Created

Defined in `main.tf`:

| Resource Address | Type | Condition / Iteration | Purpose |
| --- | --- | --- | --- |
| `azurerm_virtual_network.this` | Resource | Always (1) | Creates the Virtual Network with `address_space` and `tags` |
| `azurerm_subnet.this` | Resource | `for_each = var.subnets` | Creates each subnet with `address_prefixes` and optional `service_endpoints` |
| `azurerm_network_security_group.this` | Resource | `count = var.enable_nsg ? 1 : 0` | Creates `${var.name}-nsg` with optional SSH and custom rules |
| `azurerm_subnet_network_security_group_association.this` | Resource | `for_each = var.enable_nsg ? azurerm_subnet.this : {}` | Associates the NSG with every subnet in the VNet |

## 5. Module Inputs

See the `Inputs` table inside the `terraform-docs` section below for all 9 variables from `variables.tf`.

Key validation rules enforced by `variables.tf`:

- `name`: 2–64 chars matching `^[a-zA-Z0-9][a-zA-Z0-9._-]{0,62}[a-zA-Z0-9_]$`.
- `resource_group_name` and `location`: must be non-empty after trimming whitespace.
- `address_space`: at least one valid CIDR block (`cidrhost(cidr, 0)`).
- `subnets`: non-empty map; each key is a valid Azure subnet name (2–80 chars) with at least one valid CIDR in `address_prefixes`.
- `allowed_ssh_cidrs`: valid CIDRs only; explicitly rejects `0.0.0.0/0` and `::/0`.
- `additional_security_rules`: priority `100`–`4096`, valid `direction`/`access`/`protocol`, and exactly one of `source_address_prefix` or `source_address_prefixes`.
- `tags`: must include non-empty values for `Environment`, `Project`, `Owner`, `ManagedBy`, and `Region`.

## 6. Module Outputs

See the `Outputs` table inside the `terraform-docs` section below for all 4 outputs from `outputs.tf` (`vnet_id`, `vnet_name`, `subnet_ids`, `nsg_id`).

## 7. Usage Examples

### Standard Usage (Default NSG, No Inbound SSH)

```hcl
module "vnet" {
  source = "../../modules/azure-vnet"

  name                = "vnet-ordersvc-dev-eus"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  address_space       = ["10.10.0.0/16"]

  subnets = {
    "app-subnet" = {
      address_prefixes = ["10.10.1.0/24"]
    }
    "data-subnet" = {
      address_prefixes  = ["10.10.2.0/24"]
      service_endpoints = ["Microsoft.Storage"]
    }
  }

  enable_nsg        = true
  allowed_ssh_cidrs = []

  tags = {
    Environment = "dev"
    Project     = "ordersvc"
    Owner       = "checkout-team"
    ManagedBy   = "Terraform"
    Region      = "eastus"
  }
}
```

### Custom NSG Rules Example

```hcl
module "vnet" {
  source = "../../modules/azure-vnet"

  name                = "vnet-ordersvc-prod-eus"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  address_space       = ["10.20.0.0/16"]

  subnets = {
    "app-subnet" = {
      address_prefixes = ["10.20.1.0/24"]
    }
  }

  enable_nsg        = true
  allowed_ssh_cidrs = []

  additional_security_rules = {
    "Allow-HTTPS-From-VNet" = {
      priority               = 200
      direction              = "Inbound"
      access                 = "Allow"
      protocol               = "Tcp"
      destination_port_range = "443"
      source_address_prefix  = "VirtualNetwork"
      description            = "Allow internal HTTPS traffic within the VNet."
    }
  }

  tags = {
    Environment = "prod"
    Project     = "ordersvc"
    Owner       = "checkout-team"
    ManagedBy   = "Terraform"
    Region      = "eastus"
  }
}
```

## 8. Optional NSG Configuration

- `enable_nsg` defaults to `true`, creating `${var.name}-nsg` and associating it with every subnet defined in `var.subnets`.
- Set `enable_nsg = false` to skip both NSG creation and subnet associations (`output.nsg_id` returns `null`). Note that `environments/prod/variables.tf` enforces `enable_nsg = true`.
- When `allowed_ssh_cidrs` is non-empty and `enable_nsg = true`, a single `Allow-SSH-Inbound` rule is created at priority `100` (TCP/22).
- `additional_security_rules` adds extra rules keyed by rule name. Avoid reusing priority `100` (Inbound) or name `Allow-SSH-Inbound` when `allowed_ssh_cidrs` is non-empty.

## 9. Security Considerations

- **Deny public SSH by default:** `allowed_ssh_cidrs` defaults to `[]`, so no inbound SSH rule is created unless explicitly specified.
- **Public CIDR guard:** Variable validation blocks `0.0.0.0/0` and `::/0` at validate/plan time.
- **Default Azure NSG baseline:** Relies on Azure's built-in `DenyAllInBound` (priority 65500) without overriding `AllowVnetInBound`.
- **Mandatory governance tags:** Enforced at the module boundary so untagged networks fail validation early.
- **Non-disruptive subnet changes:** Using `for_each` keyed by subnet name prevents recreating unrelated subnets when one subnet is added or removed.

## 10. Reuse Across Dev and Prod Environments

Both root modules call `source = "../../modules/azure-vnet"` with isolated inputs:

| Parameter | `environments/dev` | `environments/prod` |
| --- | --- | --- |
| `name` | `vnet-${project}-dev-${region_short}` | `vnet-${project}-prod-${region_short}` |
| `address_space` | `["10.10.0.0/16"]` (from `configs/dev.tfvars`) | `["10.20.0.0/16"]` (from `configs/prod.tfvars`) |
| `subnets` | `app-subnet` (`10.10.1.0/24`) | `app-subnet` (`10.20.1.0/24`) |
| `enable_nsg` | Default `true` (toggleable) | Required `true` (enforced by validation) |
| `allowed_ssh_cidrs` | `[]` | `[]` |
| Downstream wiring | `module.vnet.subnet_ids[var.app_subnet_name]` attaches VM NIC | `module.vnet.subnet_ids[var.app_subnet_name]` attaches VM NIC |

## Unit Testing

`tests/azure_vnet.tftest.hcl` contains 8 plan-mode tests using `mock_provider "azurerm" {}` (no Azure credentials or billable resources required):

- `creates_vnet_subnets_and_nsg_by_default`
- `disables_nsg_when_requested`
- `adds_ssh_rule_for_trusted_cidr`
- `adds_additional_security_rules`
- `rejects_public_ssh_cidr`
- `rejects_missing_mandatory_tags`
- `rejects_invalid_vnet_cidr`
- `rejects_empty_subnets`

```bash
terraform init -backend=false
terraform test
```

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| terraform | >= 1.7.0, < 2.0.0 |
| azurerm | ~> 4.0 |

## Providers

| Name | Version |
|------|---------|
| azurerm | ~> 4.0 |

## Resources

| Name | Type |
|------|------|
| azurerm_network_security_group.this | resource |
| azurerm_subnet.this | resource |
| azurerm_subnet_network_security_group_association.this | resource |
| azurerm_virtual_network.this | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| additional_security_rules | Optional map of additional NSG security rules keyed by rule name. | `map(object({ priority = number, direction = string, access = string, protocol = string, source_port_range = optional(string, "*"), destination_port_range = string, source_address_prefix = optional(string), source_address_prefixes = optional(list(string)), destination_address_prefix = optional(string, "*"), description = optional(string) }))` | `{}` | no |
| address_space | List of IPv4/IPv6 CIDR blocks assigned to the Virtual Network. | `list(string)` | n/a | yes |
| allowed_ssh_cidrs | List of trusted source CIDR blocks allowed inbound SSH (TCP/22) when enable_nsg is true. Leave empty to deny all inbound SSH by default. | `list(string)` | `[]` | no |
| enable_nsg | Whether to create a Network Security Group and associate it with all subnets. | `bool` | `true` | no |
| location | Azure region where networking resources are deployed (e.g., eastus). | `string` | n/a | yes |
| name | Name of the Azure Virtual Network (must follow Azure naming constraints). | `string` | n/a | yes |
| resource_group_name | Name of the existing Resource Group where the VNet and optional NSG are created. | `string` | n/a | yes |
| subnets | Map of subnet configurations keyed by subnet name. | `map(object({ address_prefixes = list(string), service_endpoints = optional(list(string), []) }))` | n/a | yes |
| tags | Resource tags applied to all taggable networking resources. Must include Environment, Project, Owner, ManagedBy, and Region. | `map(string)` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| nsg_id | Resource ID of the Network Security Group when enable_nsg is true, otherwise null. |
| subnet_ids | Map of subnet names to their Azure resource IDs for downstream compute and service wiring. |
| vnet_id | Resource ID of the created Azure Virtual Network. |
| vnet_name | Name of the created Azure Virtual Network. |
<!-- END_TF_DOCS -->
