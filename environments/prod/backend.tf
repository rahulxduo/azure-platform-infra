terraform {
  backend "azurerm" {
    # Backend resource_group_name, storage_account_name, and container_name
    # are supplied dynamically via -backend-config in GitHub Actions or CLI.
    # For enterprise production, point prod at a separate Storage Account in
    # a dedicated production subscription.
    key              = "prod/terraform.tfstate"
    use_azuread_auth = true
  }
}
