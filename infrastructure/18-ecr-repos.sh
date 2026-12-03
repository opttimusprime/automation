#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "18-ecr-repos"

validate_aws_account

COMPONENT_DIR="${TERRAFORM_ENV_ROOT}/platform/security/ecr-repos"

require_directory "${COMPONENT_DIR}"

log_info "Starting 18-ecr-repos deployment"

terraform_deploy "${COMPONENT_DIR}"

log_success "18-ecr-repos deployment completed"
