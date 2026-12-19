variable "project_name" {
  description = "Short project or application identifier used in naming and tagging."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,18}[a-z0-9]$", var.project_name))
    error_message = "project_name must be 3-20 lowercase alphanumeric characters or hyphens."
  }
}

variable "environment" {
  description = "Target environment name. Must be 'dev' for this root module."
  type        = string

  validation {
    condition     = var.environment == "dev"
    error_message = "The dev root module only accepts environment = \"dev\"."
  }
}

variable "location" {
  description = "Azure region for deployment."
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
  description = "CIDR address space assigned to the dev Virtual Network."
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
  description = "Enable NSG creation and association on all subnets."
  type        = bool
  default     = true
}

variable "allowed_ssh_cidrs" {
  description = "Trusted CIDR blocks allowed inbound SSH (TCP/22). Keep empty by default."
  type        = list(string)
  default     = []
}

variable "vm_size" {
  description = "Azure VM SKU. Keep small (e.g., Standard_B1s) for cost-conscious dev environments."
  type        = string
  default     = "Standard_B1s"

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
  description = "Azure Storage replication type. Default is LRS for low-cost dev testing."
  type        = string
  default     = "LRS"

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
