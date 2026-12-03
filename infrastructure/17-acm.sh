#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "17-acm"

validate_aws_account

COMPONENT_DIR="${TERRAFORM_ENV_ROOT}/platform/security/acm"

require_directory "${COMPONENT_DIR}"

log_info "Starting 17-acm deployment"

terraform_deploy "${COMPONENT_DIR}"

log_success "17-acm deployment completed"
