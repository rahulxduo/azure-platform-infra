output "resource_group_name" {
  description = "Name of the prod Resource Group."
  value       = azurerm_resource_group.this.name
}

output "resource_group_id" {
  description = "Resource ID of the prod Resource Group."
  value       = azurerm_resource_group.this.id
}

output "vnet_id" {
  description = "Resource ID of the prod Virtual Network."
  value       = module.vnet.vnet_id
}

output "vnet_name" {
  description = "Name of the prod Virtual Network."
  value       = module.vnet.vnet_name
}

output "subnet_ids" {
  description = "Map of subnet names to resource IDs in prod."
  value       = module.vnet.subnet_ids
}

output "nsg_id" {
  description = "Resource ID of the prod NSG (null if disabled)."
  value       = module.vnet.nsg_id
}

output "vm_id" {
  description = "Resource ID of the prod Linux VM."
  value       = azurerm_linux_virtual_machine.app_vm.id
}

output "vm_name" {
  description = "Name of the prod Linux VM."
  value       = azurerm_linux_virtual_machine.app_vm.name
}

output "vm_private_ip" {
  description = "Private IP address assigned to the prod Linux VM NIC."
  value       = azurerm_network_interface.vm_nic.private_ip_address
}

output "storage_account_id" {
  description = "Resource ID of the prod Storage Account."
  value       = azurerm_storage_account.artifacts.id
}

output "storage_account_name" {
  description = "Globally unique name of the prod Storage Account."
  value       = azurerm_storage_account.artifacts.name
}

output "storage_container_name" {
  description = "Name of the private Blob container in prod."
  value       = azurerm_storage_container.data.name
}
