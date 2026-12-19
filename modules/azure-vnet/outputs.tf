output "vnet_id" {
  description = "Resource ID of the created Azure Virtual Network."
  value       = azurerm_virtual_network.this.id
}

output "vnet_name" {
  description = "Name of the created Azure Virtual Network."
  value       = azurerm_virtual_network.this.name
}

output "subnet_ids" {
  description = "Map of subnet names to their Azure resource IDs for downstream compute and service wiring."
  value       = { for name, subnet in azurerm_subnet.this : name => subnet.id }
}

output "nsg_id" {
  description = "Resource ID of the Network Security Group when enable_nsg is true, otherwise null."
  value       = var.enable_nsg ? azurerm_network_security_group.this[0].id : null
}
