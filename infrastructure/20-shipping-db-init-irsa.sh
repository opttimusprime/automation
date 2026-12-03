#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# SHIPPING DATABASE INITIALIZATION IRSA DEPLOYMENT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "20-shipping-db-init-irsa"

validate_aws_account

IRSA_DIR="${TERRAFORM_ENV_ROOT}/platform/security/irsa/shipping-db-init"

require_directory "${IRSA_DIR}"

log_info "Starting Shipping DB Init IRSA deployment"

terraform_deploy "${IRSA_DIR}"

log_success "Shipping DB Init IRSA deployment completed"

terraform -chdir="${IRSA_DIR}" output