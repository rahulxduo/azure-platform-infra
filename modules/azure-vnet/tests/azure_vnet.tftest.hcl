mock_provider "azurerm" {
  mock_resource "azurerm_virtual_network" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ordersvc-dev-eus/providers/Microsoft.Network/virtualNetworks/vnet-ordersvc-dev-eus"
    }
  }

  mock_resource "azurerm_subnet" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ordersvc-dev-eus/providers/Microsoft.Network/virtualNetworks/vnet-ordersvc-dev-eus/subnets/app-subnet"
    }
  }

  mock_resource "azurerm_network_security_group" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ordersvc-dev-eus/providers/Microsoft.Network/networkSecurityGroups/vnet-ordersvc-dev-eus-nsg"
    }
  }
}

variables {
  name                = "vnet-ordersvc-dev-eus"
  resource_group_name = "rg-ordersvc-dev-eus"
  location            = "eastus"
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
    Owner       = "platform-team"
    ManagedBy   = "Terraform"
    Region      = "eastus"
  }
}

run "creates_vnet_subnets_and_nsg_by_default" {
  command = apply

  assert {
    condition     = azurerm_virtual_network.this.name == "vnet-ordersvc-dev-eus"
    error_message = "VNet name did not match expected input."
  }

  assert {
    condition     = length(azurerm_subnet.this) == 2
    error_message = "Expected 2 subnets to be planned."
  }

  assert {
    condition     = length(azurerm_network_security_group.this) == 1
    error_message = "Expected 1 NSG when enable_nsg is true."
  }

  assert {
    condition     = length(azurerm_network_security_group.this[0].security_rule) == 0
    error_message = "Expected no inbound SSH rules when allowed_ssh_cidrs is empty."
  }

  assert {
    condition     = length(azurerm_subnet_network_security_group_association.this) == 2
    error_message = "Expected NSG to be associated with both subnets."
  }

  assert {
    condition     = output.vnet_name == "vnet-ordersvc-dev-eus"
    error_message = "vnet_name output did not match VNet name."
  }

  assert {
    condition     = length(output.subnet_ids) == 2
    error_message = "subnet_ids output should contain both subnets."
  }
}

run "disables_nsg_when_requested" {
  command = plan

  variables {
    enable_nsg = false
  }

  assert {
    condition     = length(azurerm_network_security_group.this) == 0
    error_message = "Expected no NSG when enable_nsg is false."
  }

  assert {
    condition     = length(azurerm_subnet_network_security_group_association.this) == 0
    error_message = "Expected no NSG associations when enable_nsg is false."
  }

  assert {
    condition     = output.nsg_id == null
    error_message = "Expected nsg_id output to be null when enable_nsg is false."
  }
}

run "adds_ssh_rule_for_trusted_cidr" {
  command = apply

  variables {
    allowed_ssh_cidrs = ["203.0.113.10/32"]
  }

  assert {
    condition     = length(azurerm_network_security_group.this[0].security_rule) == 1
    error_message = "Expected exactly one SSH rule when allowed_ssh_cidrs has a trusted CIDR."
  }
}

run "adds_additional_security_rules" {
  command = apply

  variables {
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
  }

  assert {
    condition     = length(azurerm_network_security_group.this[0].security_rule) == 1
    error_message = "Expected custom security rule to be added."
  }
}

run "rejects_public_ssh_cidr" {
  command = plan

  variables {
    allowed_ssh_cidrs = ["0.0.0.0/0"]
  }

  expect_failures = [
    var.allowed_ssh_cidrs,
  ]
}

run "rejects_missing_mandatory_tags" {
  command = plan

  variables {
    tags = {
      Environment = "dev"
    }
  }

  expect_failures = [
    var.tags,
  ]
}

run "rejects_invalid_vnet_cidr" {
  command = plan

  variables {
    address_space = ["not-a-cidr"]
  }

  expect_failures = [
    var.address_space,
  ]
}

run "rejects_empty_subnets" {
  command = plan

  variables {
    subnets = {}
  }

  expect_failures = [
    var.subnets,
  ]
}
