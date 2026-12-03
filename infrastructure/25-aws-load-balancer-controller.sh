#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# AWS LOAD BALANCER CONTROLLER DEPLOYMENT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "25-aws-load-balancer-controller"

validate_aws_account

ALB_CONTROLLER_DIR="${TERRAFORM_ENV_ROOT}/platform/networking/aws-load-balancer-controller"

require_directory "${ALB_CONTROLLER_DIR}"

log_info "Starting AWS Load Balancer Controller deployment"

terraform_deploy "${ALB_CONTROLLER_DIR}"

log_success "AWS Load Balancer Controller deployment completed"