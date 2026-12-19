variable "project_name" {
  description = "Short project or application identifier used in naming and tagging."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,18}[a-z0-9]$", var.project_name))
    error_message = "project_name must be 3-20 lowercase alphanumeric characters or hyphens."
  }
}

variable "environment" {
  description = "Target environment name. Must be 'prod' for this root module."
  type        = string

  validation {
    condition     = var.environment == "prod"
    error_message = "The prod root module only accepts environment = \"prod\"."
  }
}

variable "location" {
  description = "Azure region for production deployment."
  type        = string
  default     = "eastus"

  validation {
    condition     = length(trimspace(var.location)) > 0
    error_message = "location must not be empty."
  }
}

variable "region_short" {
  description = "Short region code used in resource naming (e.g., eus for eastus)."
  type        = string
  default     = "eus"

  validation {
    condition     = can(regex("^[a-z0-9]{2,6}$", var.region_short))
    error_message = "region_short must be 2-6 lowercase alphanumeric characters."
  }
}

variable "owner" {
  description = "Owning team or person recorded in mandatory tags."
  type        = string

  validation {
    condition     = length(trimspace(var.owner)) > 0
    error_message = "owner must not be empty."
  }
}

variable "vnet_address_space" {
  description = "CIDR address space assigned to the production Virtual Network (must not overlap with dev)."
  type        = list(string)
}

variable "subnets" {
  description = "Map of subnet configurations keyed by subnet name. Must include app_subnet_name."
  type = map(object({
    address_prefixes  = list(string)
    service_endpoints = optional(list(string), [])
  }))

  validation {
    condition     = length(var.subnets) > 0
    error_message = "At least one subnet must be defined."
  }
}

variable "app_subnet_name" {
  description = "Key of the subnet in var.subnets where the Linux VM NIC is attached."
  type        = string
  default     = "app-subnet"
}

variable "enable_nsg" {
  description = "Enable NSG creation and association on all production subnets."
  type        = bool
  default     = true

  validation {
    condition     = var.enable_nsg == true
    error_message = "Production requires enable_nsg = true."
  }
}

variable "allowed_ssh_cidrs" {
  description = "Trusted CIDR blocks allowed inbound SSH (TCP/22). Keep empty in production; use Bastion or VPN/JIT access."
  type        = list(string)
  default     = []
}

variable "vm_size" {
  description = "Azure VM SKU for production (override to right-size for workload SLA; default kept modest for demo safety)."
  type        = string
  default     = "Standard_B2s"

  validation {
    condition     = length(trimspace(var.vm_size)) > 0
    error_message = "vm_size must not be empty."
  }
}

variable "admin_username" {
  description = "Admin username configured on the Linux VM."
  type        = string
  default     = "azureuser"

  validation {
    condition     = can(regex("^[a-z_][a-z0-9_-]{0,31}$", var.admin_username)) && !contains(["root", "admin", "administrator"], lower(var.admin_username))
    error_message = "admin_username must be a valid non-reserved Linux username."
  }
}

variable "ssh_public_key" {
  description = "OpenSSH public key string for VM authentication (NEVER pass a private key)."
  type        = string

  validation {
    condition     = can(regex("^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521)) [A-Za-z0-9+/=]+", trimspace(var.ssh_public_key)))
    error_message = "ssh_public_key must be a valid OpenSSH public key string (ssh-ed25519, ssh-rsa, or ecdsa)."
  }
}

variable "storage_account_prefix" {
  description = "Lowercase alphanumeric prefix (3-12 chars) combined with env/region to form a globally unique Storage Account name."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,12}$", var.storage_account_prefix))
    error_message = "storage_account_prefix must be 3-12 lowercase alphanumeric characters."
  }
}

variable "storage_replication_type" {
  description = "Azure Storage replication type for production. Defaults to ZRS for zone resilience."
  type        = string
  default     = "ZRS"

  validation {
    condition     = contains(["LRS", "ZRS", "GRS", "RAGRS"], var.storage_replication_type)
    error_message = "storage_replication_type must be one of LRS, ZRS, GRS, or RAGRS."
  }
}

variable "tags" {
  description = "Additional optional tags merged with mandatory governance tags."
  type        = map(string)
  default     = {}
}
