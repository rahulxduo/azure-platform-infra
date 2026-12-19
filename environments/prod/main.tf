resource "azurerm_resource_group" "this" {
  name     = local.resource_group_name
  location = var.location
  tags     = local.common_tags
}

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

resource "azurerm_network_interface" "vm_nic" {
  name                = local.nic_name
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = local.common_tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = module.vnet.subnet_ids[var.app_subnet_name]
    private_ip_address_allocation = "Dynamic"
  }

  lifecycle {
    precondition {
      condition     = contains(keys(var.subnets), var.app_subnet_name)
      error_message = "var.app_subnet_name (\"${var.app_subnet_name}\") must match a key defined in var.subnets."
    }
  }
}

resource "azurerm_linux_virtual_machine" "app_vm" {
  name                            = local.vm_name
  resource_group_name             = azurerm_resource_group.this.name
  location                        = azurerm_resource_group.this.location
  size                            = var.vm_size
  admin_username                  = var.admin_username
  network_interface_ids           = [azurerm_network_interface.vm_nic.id]
  disable_password_authentication = true
  tags                            = local.common_tags

  admin_ssh_key {
    username   = var.admin_username
    public_key = trimspace(var.ssh_public_key)
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
}

resource "azurerm_storage_account" "artifacts" {
  name                            = local.storage_account_name
  resource_group_name             = azurerm_resource_group.this.name
  location                        = azurerm_resource_group.this.location
  account_tier                    = "Standard"
  account_replication_type        = var.storage_replication_type
  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  allow_nested_items_to_be_public = false
  default_to_oauth_authentication = true
  tags                            = local.common_tags

  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 30
    }

    container_delete_retention_policy {
      days = 30
    }
  }

  # Deny public network traffic by default (satisfies Trivy AZU-0012).
  # In enterprise production, pair with Azure Private Endpoints and self-hosted runners.
  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
  }

  # For enterprise production with private runners/Bastion, add:
  #   public_network_access_enabled = false
  #   shared_access_key_enabled     = false
  # and connect via Azure Private Endpoint.
  # Add `lifecycle { prevent_destroy = true }` in live production.
}

resource "azurerm_storage_container" "data" {
  name                  = local.container_name
  storage_account_id    = azurerm_storage_account.artifacts.id
  container_access_type = "private"
}
