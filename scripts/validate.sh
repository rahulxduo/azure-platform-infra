#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

echo "==> Running local validation for azure-platform-infra"
echo "    Repository root: ${REPO_ROOT}"
echo ""

MISSING_REQUIRED=0

require_tool() {
  local tool="$1"
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "[MISSING] ${tool} is not installed."
    MISSING_REQUIRED=1
    return 1
  fi
  echo "[OK] ${tool}: $(command -v "${tool}")"
  return 0
}

check_optional_tool() {
  local tool="$1"
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "[SKIP] ${tool} is not installed (optional locally; runs in GitHub Actions CI)."
    return 1
  fi
  echo "[OK] ${tool}: $(command -v "${tool}")"
  return 0
}

echo "--- Checking tools ---"
require_tool terraform || true
check_optional_tool tflint || true
check_optional_tool trivy || true
check_optional_tool terraform-docs || true
echo ""

if [[ "${MISSING_REQUIRED}" -ne 0 ]]; then
  echo "Required tool 'terraform' is missing. Install Terraform >= 1.7.0 and re-run this script."
  exit 1
fi

echo "--- terraform fmt -check -recursive ---"
terraform fmt -check -recursive

for target in "modules/azure-vnet" "environments/dev" "environments/prod"; do
  echo ""
  echo "--- Validate: ${target} ---"
  (
    cd "${REPO_ROOT}/${target}"
    terraform init -backend=false -input=false
    terraform validate
  )
done

echo ""
echo "--- terraform test: modules/azure-vnet ---"
(
  cd "${REPO_ROOT}/modules/azure-vnet"
  terraform test
)

if command -v tflint >/dev/null 2>&1; then
  echo ""
  echo "--- tflint --recursive ---"
  tflint --init
  tflint --recursive
fi

if command -v trivy >/dev/null 2>&1; then
  echo ""
  echo "--- trivy config scan ---"
  trivy config --severity HIGH,CRITICAL --exit-code 1 .
fi

if command -v terraform-docs >/dev/null 2>&1; then
  echo ""
  echo "--- terraform-docs check ---"
  terraform-docs -c .terraform-docs.yml --output-check modules/azure-vnet
fi

echo ""
echo "==> All executable local checks completed successfully."
