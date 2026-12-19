variable "name" {
  description = "Name of the Azure Virtual Network (must follow Azure naming constraints)."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9._-]{0,62}[a-zA-Z0-9_]$", var.name))
    error_message = "VNet name must be 2-64 characters, start with alphanumeric, end with alphanumeric or underscore, and contain only letters, numbers, periods, hyphens, or underscores."
  }
}

variable "resource_group_name" {
  description = "Name of the existing Resource Group where the VNet and optional NSG are created."
  type        = string

  validation {
    condition     = length(trimspace(var.resource_group_name)) > 0
    error_message = "resource_group_name must not be empty."
  }
}

variable "location" {
  description = "Azure region where networking resources are deployed (e.g., eastus)."
  type        = string

  validation {
    condition     = length(trimspace(var.location)) > 0
    error_message = "location must not be empty."
  }
}

variable "address_space" {
  description = "List of IPv4/IPv6 CIDR blocks assigned to the Virtual Network."
  type        = list(string)

  validation {
    condition     = length(var.address_space) > 0 && alltrue([for cidr in var.address_space : can(cidrhost(cidr, 0))])
    error_message = "address_space must contain at least one valid CIDR block (e.g., [\"10.10.0.0/16\"])."
  }
}

variable "subnets" {
  description = "Map of subnet configurations keyed by subnet name."
  type = map(object({
    address_prefixes  = list(string)
    service_endpoints = optional(list(string), [])
  }))

  validation {
    condition     = length(var.subnets) > 0
    error_message = "At least one subnet must be defined in subnets."
  }

  validation {
    condition = alltrue([
      for name, subnet in var.subnets :
      can(regex("^[a-zA-Z0-9][a-zA-Z0-9._-]{0,78}[a-zA-Z0-9_]$", name)) &&
      length(subnet.address_prefixes) > 0 &&
      alltrue([for prefix in subnet.address_prefixes : can(cidrhost(prefix, 0))])
    ])
    error_message = "Each subnet name must be a valid Azure subnet name (2-80 chars) and define at least one valid CIDR in address_prefixes."
  }
}

variable "enable_nsg" {
  description = "Whether to create a Network Security Group and associate it with all subnets."
  type        = bool
  default     = true
}

variable "allowed_ssh_cidrs" {
  description = "List of trusted source CIDR blocks allowed inbound SSH (TCP/22) when enable_nsg is true. Leave empty to deny all inbound SSH by default."
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for cidr in var.allowed_ssh_cidrs :
      can(cidrhost(cidr, 0)) && !contains(["0.0.0.0/0", "::/0"], trimspace(cidr))
    ])
    error_message = "Each entry in allowed_ssh_cidrs must be a valid CIDR block and must not allow public access (0.0.0.0/0 or ::/0)."
  }
}

variable "additional_security_rules" {
  description = "Optional map of additional NSG security rules keyed by rule name."
  type = map(object({
    priority                   = number
    direction                  = string
    access                     = string
    protocol                   = string
    source_port_range          = optional(string, "*")
    destination_port_range     = string
    source_address_prefix      = optional(string)
    source_address_prefixes    = optional(list(string))
    destination_address_prefix = optional(string, "*")
    description                = optional(string)
  }))
  default = {}

  validation {
    condition = alltrue([
      for rule in values(var.additional_security_rules) :
      rule.priority >= 100 && rule.priority <= 4096 &&
      contains(["Inbound", "Outbound"], rule.direction) &&
      contains(["Allow", "Deny"], rule.access) &&
      contains(["Tcp", "Udp", "Icmp", "Esp", "Ah", "*"], rule.protocol) &&
      ((rule.source_address_prefix != null) != (rule.source_address_prefixes != null))
    ])
    error_message = "Each rule in additional_security_rules must have priority 100-4096, valid direction/access/protocol, and exactly one of source_address_prefix or source_address_prefixes."
  }
}

variable "tags" {
  description = "Resource tags applied to all taggable networking resources. Must include Environment, Project, Owner, ManagedBy, and Region."
  type        = map(string)

  validation {
    condition = alltrue([
      for key in ["Environment", "Project", "Owner", "ManagedBy", "Region"] :
      length(trimspace(lookup(var.tags, key, ""))) > 0
    ])
    error_message = "tags must include non-empty values for all mandatory keys: Environment, Project, Owner, ManagedBy, and Region."
  }
}
