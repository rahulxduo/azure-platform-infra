# azure-platform-infra

Platform-owned Terraform modules and GitHub Actions workflows for provisioning Azure infrastructure.

## Overview

This repository owns the reusable Azure VNet module, the `dev` and `prod` environment configurations, validation tests, and deployment workflows. The companion [application-team repository](https://github.com/rahulxduo/app-team-infra-pipeline) contains only environment values and a small caller workflow.

Application teams can request infrastructure through that configuration repository without maintaining or understanding Terraform internals. The platform workflow applies the shared checks, security rules, and deployment process.

## Implemented

- Reusable VNet module with multiple subnets, optional NSGs, input validation, and outputs.
- Development and production configurations with separate CIDRs and remote state keys.
- Linux VMs using SSH public keys, with no public IPs or password authentication.
- Storage Accounts with HTTPS, TLS 1.2, private containers, and deny-by-default network rules.
- GitHub Actions CI and reusable plan/apply workflows; production apply is designed to require environment approval.

## Validation and Plan Status

The module CI workflow runs Terraform formatting, validation, mocked tests, linting, security scanning, and documentation checks. A prior CI run completed successfully: [platform CI run](https://github.com/rahulxduo/azure-platform-infra/actions/runs/50450670477).

A live Azure plan is **PENDING**. The caller workflow reached Azure Login but lacked the required OIDC credentials, so no Azure plan or deployment is claimed.

## Documents

- [Submission summary](docs/submission.md)
- [Submission PDF](docs/submission.pdf)
- [Deployment setup guide](docs/deployment-guide.md)

## Cost Notes

Development defaults use a small `Standard_B1s` VM and `Standard_LRS` storage. No price or free-tier guarantee is implied; cost depends on subscription, region, resource use, and runtime.
