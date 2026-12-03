#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# KUBERNETES STORAGECLASS DEPLOYMENT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "24-storageclass"

validate_aws_account

STORAGECLASS_DIR="${TERRAFORM_ENV_ROOT}/platform/storage/storageclass"

require_directory "${STORAGECLASS_DIR}"

log_info "Starting Kubernetes StorageClass deployment"

terraform_deploy "${STORAGECLASS_DIR}"

log_success "Kubernetes StorageClass deployment completed"