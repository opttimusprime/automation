#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "20-shipping-db-init-irsa"

validate_aws_account

COMPONENT_DIR="${TERRAFORM_ENV_ROOT}/platform/security/irsa/shipping-db-init"

require_directory "${COMPONENT_DIR}"

log_info "Starting 20-shipping-db-init-irsa deployment"

terraform_deploy "${COMPONENT_DIR}"

log_success "20-shipping-db-init-irsa deployment completed"
