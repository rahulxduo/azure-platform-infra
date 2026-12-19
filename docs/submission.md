# Azure DevOps Technical Challenge

**Candidate:** Rahul Saggam

**Submission:** Azure infrastructure using Terraform and GitHub Actions

## 1. Project Overview

The challenge is to create reusable Terraform for Azure networking, use it in development and production, add supporting resources, and provide clear tests and deployment automation.

## 2. Solution Architecture

The work is split between two public repositories. This is a good fit for teams where application engineers need to request infrastructure but do not need to maintain or understand Terraform internals. In my experience working with multiple engineering teams, this separation keeps their day-to-day interface simple while the platform team controls reusable code, security rules, and deployment steps.

- [Platform repository](https://github.com/rahulxduo/azure-platform-infra): Terraform module, environment definitions, tests, documentation, and reusable GitHub Actions workflows.
- [Application-team repository](https://github.com/rahulxduo/app-team-infra-pipeline): environment values in `configs/*.tfvars` and a small workflow that calls the platform workflow.

After the required Azure and GitHub setup is complete, an application engineer can change supported values in the application-team repository and request a plan or deployment there. Terraform execution remains in the platform workflow.

## 3. Key Technical Features

- A reusable VNet module creates a VNet and multiple subnets, supports optional NSGs and security rules, validates CIDRs and required tags, and exports resource IDs.
- Separate `dev` and `prod` root configurations use different CIDRs and remote state keys.
- Both environments define a Linux VM, private subnet, NSG, Storage Account, and private Blob container. The VM has key-based SSH and no public IP.
- Storage enforces HTTPS and TLS 1.2, blocks public blob access, and denies network traffic by default.
- GitHub Actions provides module checks, a reusable plan/apply workflow, and a manually controlled destroy workflow. Production apply is designed to require GitHub Environment approval.

## 4. Assignment Deliverables

| Requirement | Implementation |
| --- | --- |
| Reusable VNet module and tests | `modules/azure-vnet/` and `modules/azure-vnet/tests/azure_vnet.tftest.hcl` |
| Development and production infrastructure | `environments/dev/` and `environments/prod/` |
| Application configuration and workflow caller | `configs/` and `.github/workflows/pipeline.yaml` in the application-team repository |
| CI, reusable deployment, and destroy workflows | `.github/workflows/` in the platform repository |
| Submission and deployment setup | `docs/submission.md`, `docs/submission.pdf`, `docs/github-actions-execution-guide.docx`, and `docs/deployment-guide.md` |
| Real Azure plan output | **PENDING**; see the plan evidence status below |

## 5. GitHub Repositories

Both repository pages are public and were verified:

- [azure-platform-infra](https://github.com/rahulxduo/azure-platform-infra)
- [app-team-infra-pipeline](https://github.com/rahulxduo/app-team-infra-pipeline)

## 6. Terraform Plan Evidence

**Environment:** Development (`dev`)

**Status:** **PENDING**. No plan was generated; no Azure resource-change summary is available, and no Terraform apply was run.
**Evidence:** No plan output file exists, so no resource counts are claimed. The [caller workflow run](https://github.com/rahulxduo/app-team-infra-pipeline/actions/runs/50450169203) records the Azure Login failure.

## 7. Testing and Validation

- **GitHub Actions platform CI: Passed.** The [CI run](https://github.com/rahulxduo/azure-platform-infra/actions/runs/50450670477) completed successfully, including formatting, Terraform validation, mocked module tests, linting, security scanning, and the documentation job.
- **GitHub Actions Azure plan: Blocked.** The caller workflow failed at Azure Login because required OIDC credentials are not configured. No cloud plan was produced.
- **Local Terraform validation: Blocked.** Terraform and the optional local validation tools were not installed when checked.
- The successful CI run reported a non-blocking warning that `output-check` is not a supported input for the Terraform documentation action. The run succeeded, but strict documentation-difference checking should be corrected and rerun.

## 8. Security and Best Practices

Configured controls include GitHub OIDC, limited workflow permissions, validated inputs, key-only SSH, no VM public IP, and private storage. The backend uses Azure AD authentication with separate state keys. Azure authentication and deployment have not yet been demonstrated.

## 9. Cost Optimisation

Development uses a small `Standard_B1s` VM and `Standard_LRS` storage. Public IP, Bastion, NAT Gateway, and load-balancing resources are not included by default. No price or free-tier guarantee is claimed; actual cost depends on subscription, region, use, and runtime.

## 10. Design Decisions

- **Two repositories:** keeps infrastructure ownership with the platform team and gives application teams a small configuration-only interface.
- **Reusable module and workflow:** encourages consistent network rules and deployment checks without copying Terraform execution into each application repository.
- **Separate environment roots and state keys:** keeps development and production configuration and state distinct.
- **Central execution:** makes the platform workflow the shared place for validation, planning, and controlled deployment.

## 11. Setup Assumptions and Limitations

Before a real plan, an active Azure subscription, remote state storage, Entra ID federated credentials, GitHub Environment secrets, and valid SSH public keys are required. The Storage Account name must be globally unique, and the VM size and image must be available in the region. The application Storage Account blocks network traffic by default, so the runner needs an approved path to create its Blob container. See the [deployment guide](deployment-guide.md).

I tried Azure Free Account registration three times. Each time, INR 2 was debited for verification, but registration returned to the sign-up page without activating a subscription. OIDC credentials and GitHub Environment secrets therefore remain unconfigured. The caller workflow stopped at Azure sign-in before Terraform ran. This is the observed subscription/OIDC setup blocker, not a Terraform or workflow-code failure. With an active subscription and required access, I can configure OIDC and rerun the dev plan; its actual result will be reported.

Future enterprise improvements include separate production subscriptions, Azure Policy, private endpoints, stronger state isolation, and SHA-pinned third-party actions.

## 12. Conclusion

The repository demonstrates reusable Terraform, separated environment configuration, security-focused defaults, automated checks, and a platform workflow that application teams can use without owning Terraform internals. A live Azure plan remains the main outstanding assessment item.

## 13. GitHub Actions Execution Guide

- **Module checks:** The platform repository's `Module and Environment CI` workflow runs automatically for relevant pull requests and pushes to `main`. It is not a manual workflow.
- **Request a development plan:** In the application-team repository, open **Actions → Azure Infrastructure Pipeline → Run workflow**. Select branch `main`, environment `dev`, and operation `plan`. A pull request changing environment configuration also runs a plan automatically.
- **Review the result:** Open the run, inspect its steps and plan summary, and review the plan before requesting any apply. Pull requests never apply infrastructure.
- **Request an apply:** Use operation `apply` only after Azure OIDC and remote state are configured and the plan is approved. Production waits for required reviewers in the `prod` GitHub Environment.
- **Clean up:** Use **Controlled Terraform Destroy** in the platform repository only when cleanup is intended. It requires typed confirmation; production also has an explicit guard and approval gate.

For this submission, the live Azure plan is still pending because the caller workflow stopped at Azure sign-in when required OIDC credentials were unavailable.