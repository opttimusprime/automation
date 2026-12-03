#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# CLUSTER SECRET STORE DEPLOYMENT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "22-cluster-secret-store"

validate_aws_account

CLUSTER_SECRET_STORE_DIR="${TERRAFORM_ENV_ROOT}/platform/security/cluster-secret-store"

require_directory "${CLUSTER_SECRET_STORE_DIR}"

log_info "Starting ClusterSecretStore deployment"

terraform_deploy "${CLUSTER_SECRET_STORE_DIR}"

log_success "ClusterSecretStore deployment completed"