#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "24-storageclass"

validate_aws_account

COMPONENT_DIR="${TERRAFORM_ENV_ROOT}/platform/storage/storageclass"

require_directory "${COMPONENT_DIR}"

log_info "Starting 24-storageclass deployment"

terraform_deploy "${COMPONENT_DIR}"

log_success "24-storageclass deployment completed"
