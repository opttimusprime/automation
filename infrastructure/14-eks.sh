#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# EKS INFRASTRUCTURE DEPLOYMENT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "14-eks"

validate_aws_account

EKS_DIR="${TERRAFORM_ENV_ROOT}/eks"

require_directory "${EKS_DIR}"

log_info "Starting EKS infrastructure deployment"

terraform_deploy "${EKS_DIR}"

log_success "EKS infrastructure deployment completed"

terraform -chdir="${EKS_DIR}" output