# Deployment Setup

This guide lists the one-time setup required before requesting an Azure plan or deployment. The repository does not create its own backend or configure Azure credentials automatically.

## Prerequisites

- An Azure subscription and Azure CLI.
- Both public GitHub repositories: `azure-platform-infra` and `app-team-infra-pipeline`.
- A bootstrapped Azure Storage Account and private container for Terraform state.
- Microsoft Entra federated credentials and GitHub Environment secrets for OIDC.

## Bootstrap Remote State

Create the state backend outside the Terraform environment that will use it. This avoids a circular dependency. Choose a globally unique, lowercase Storage Account name.

```bash
export SUBSCRIPTION_ID="<YOUR_SUBSCRIPTION_ID>"
export LOCATION="eastus"
export STATE_RG="<YOUR_STATE_RESOURCE_GROUP>"
export STATE_STORAGE="<UNIQUE_LOWERCASE_STORAGE_NAME>"
export STATE_CONTAINER="tfstate"

az login
az account set --subscription "$SUBSCRIPTION_ID"
az group create --name "$STATE_RG" --location "$LOCATION"
az storage account create \
  --name "$STATE_STORAGE" \
  --resource-group "$STATE_RG" \
  --location "$LOCATION" \
  --sku Standard_LRS \
  --kind StorageV2 \
  --https-only true \
  --min-tls-version TLS1_2 \
  --allow-blob-public-access false
az storage container create \
  --name "$STATE_CONTAINER" \
  --account-name "$STATE_STORAGE" \
  --auth-mode login
```

Grant the deployment identities Azure Blob data access to the state container. The environment backends use separate keys: `dev/terraform.tfstate` and `prod/terraform.tfstate`.

## Configure GitHub OIDC

In Microsoft Entra ID, create federated credentials for the caller repository `rahulxduo/app-team-infra-pipeline`. Use issuer `https://token.actions.githubusercontent.com`, audience `api://AzureADTokenExchange`, and one subject per GitHub Environment:

- `repo:rahulxduo/app-team-infra-pipeline:environment:dev`
- `repo:rahulxduo/app-team-infra-pipeline:environment:prod-plan`
- `repo:rahulxduo/app-team-infra-pipeline:environment:prod`

Use separate identities and least-privilege roles. Grant deployment write access only at the required resource scope; production plan should be read-only where the backend locking permissions allow it. Add these GitHub Environment secrets in the application-team repository:

- `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, and `AZURE_SUBSCRIPTION_ID`
- `TF_STATE_RESOURCE_GROUP`, `TF_STATE_STORAGE_ACCOUNT`, and `TF_STATE_CONTAINER`

Create `dev`, `prod-plan`, and `prod` GitHub Environments. Require reviewers for `prod`.

## Prepare and Run

1. Replace each example `ssh_public_key` in `configs/dev.tfvars` and `configs/prod.tfvars` with a real OpenSSH **public** key. Never commit a private key.
2. Change `storage_account_prefix` if the resulting Azure Storage Account name is already taken.
3. Ensure the runner has an approved network path to create the application Blob container. Its Storage Account denies network traffic by default; a private runner or explicitly allowed source may be needed.
4. Open a pull request in the application-team repository to run a plan. The workflow does not apply on pull requests.
5. For deployment, manually run **Actions → Azure Infrastructure Pipeline** with `operation: apply`. Production waits for the `prod` Environment approval.

A live Azure plan has not yet been generated for this submission. The application workflow previously stopped at Azure Login because OIDC credentials were unavailable.

## Cleanup

Use **Actions → Controlled Terraform Destroy** in the platform repository. The workflow requires typed confirmation; production also requires the explicit production-destroy guard and environment approval.
