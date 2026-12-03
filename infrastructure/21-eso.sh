#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "21-eso"

validate_aws_account

COMPONENT_DIR="${TERRAFORM_ENV_ROOT}/platform/security/eso"

require_directory "${COMPONENT_DIR}"

log_info "Starting 21-eso deployment"

terraform_deploy "${COMPONENT_DIR}"

log_success "21-eso deployment completed"
