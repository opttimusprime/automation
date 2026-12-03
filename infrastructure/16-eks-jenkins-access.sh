#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# JENKINS EKS ACCESS CONFIGURATION
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "16-eks-jenkins-access"

require_commands aws terraform

validate_aws_account

EKS_DIR="${TERRAFORM_ENV_ROOT}/eks"

require_directory "${EKS_DIR}"

log_info "Enabling Jenkins access to EKS"

printf 'enable_jenkins_access = true\n' \
    > "${EKS_DIR}/jenkins-access.auto.tfvars"

terraform_deploy "${EKS_DIR}"

log_success "Jenkins EKS access configured"
