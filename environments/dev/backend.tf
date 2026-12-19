terraform {
  backend "azurerm" {
    # Backend resource_group_name, storage_account_name, and container_name
    # are supplied dynamically via -backend-config in GitHub Actions or CLI
    # so no environment-specific account identifiers are hardcoded in Git.
    key              = "dev/terraform.tfstate"
    use_azuread_auth = true
  }
}
