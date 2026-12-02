#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# VPC INFRASTRUCTURE DEPLOYMENT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "12-vpc"

validate_aws_account

log_info "Starting VPC infrastructure deployment"

terraform_deploy "${VPC_DIR}"

log_success "VPC infrastructure deployment completed"

terraform -chdir="${VPC_DIR}" output