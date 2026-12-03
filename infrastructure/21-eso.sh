#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# EXTERNAL SECRETS OPERATOR DEPLOYMENT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "21-eso"

validate_aws_account

ESO_DIR="${TERRAFORM_ENV_ROOT}/platform/security/eso"

require_directory "${ESO_DIR}"

log_info "Starting External Secrets Operator deployment"

terraform_deploy "${ESO_DIR}"

log_success "External Secrets Operator deployment completed"