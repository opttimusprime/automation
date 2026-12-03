#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "23-ebs-csi"

validate_aws_account

COMPONENT_DIR="${TERRAFORM_ENV_ROOT}/platform/storage/ebs-csi"

require_directory "${COMPONENT_DIR}"

log_info "Starting 23-ebs-csi deployment"

terraform_deploy "${COMPONENT_DIR}"

log_success "23-ebs-csi deployment completed"
