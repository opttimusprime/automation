#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# EXTERNAL DNS DEPLOYMENT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "26-external-dns"

validate_aws_account

EXTERNAL_DNS_DIR="${TERRAFORM_ENV_ROOT}/platform/networking/external-dns"

require_directory "${EXTERNAL_DNS_DIR}"

log_info "Starting ExternalDNS deployment"

terraform_deploy "${EXTERNAL_DNS_DIR}"

log_success "ExternalDNS deployment completed"