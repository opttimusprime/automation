#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# ECR REPOSITORIES DEPLOYMENT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "18-ecr-repos"

validate_aws_account

ECR_DIR="${TERRAFORM_ENV_ROOT}/platform/security/ecr-repos"

require_directory "${ECR_DIR}"

log_info "Starting ECR repositories deployment"

terraform_deploy "${ECR_DIR}"

log_success "ECR repositories deployment completed"

aws ecr describe-repositories \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}" \
    --query 'repositories[].{Name:repositoryName,URI:repositoryUri}' \
    --output table