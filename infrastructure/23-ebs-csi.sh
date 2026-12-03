#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# AWS EBS CSI DRIVER DEPLOYMENT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "23-ebs-csi"

validate_aws_account

EBS_CSI_DIR="${TERRAFORM_ENV_ROOT}/platform/storage/ebs-csi"

require_directory "${EBS_CSI_DIR}"

log_info "Starting AWS EBS CSI Driver deployment"

terraform_deploy "${EBS_CSI_DIR}"

log_success "AWS EBS CSI Driver deployment completed"