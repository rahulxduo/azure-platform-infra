locals {
  prefix = "${var.project_name}-${var.environment}-${var.region_short}"

  resource_group_name  = "rg-${local.prefix}"
  vnet_name            = "vnet-${local.prefix}"
  nic_name             = "nic-${local.prefix}-01"
  vm_name              = "vm-${local.prefix}-01"
  storage_account_name = substr(lower(replace("${var.storage_account_prefix}${var.environment}${var.region_short}st", "/[^a-zA-Z0-9]/", "")), 0, 24)
  container_name       = "app-data"

  common_tags = merge(
    var.tags,
    {
      Environment = var.environment
      Project     = var.project_name
      Owner       = var.owner
      ManagedBy   = "Terraform"
      Region      = var.location
    }
  )
}
