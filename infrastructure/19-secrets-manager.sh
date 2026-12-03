#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# AWS SECRETS MANAGER DEPLOYMENT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "19-secrets-manager"

validate_aws_account

SECRETS_DIR="${TERRAFORM_ENV_ROOT}/platform/security/secrets-manager"

require_directory "${SECRETS_DIR}"

COMPONENTS=(
    mongodb
    catalogue
    user
    mysql
    rabbitmq
)

for component in "${COMPONENTS[@]}"; do

    log_separator

    log_info "Deploying secret: ${component}"

    terraform_deploy "${SECRETS_DIR}/${component}"

    log_success "${component} secret deployment completed"

done

log_separator

log_info "Listing RoboShop DEV secrets"

aws secretsmanager list-secrets \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}" \
    --filters "Key=name,Values=${PROJECT_NAME}/${ENVIRONMENT}/" \
    --query 'SecretList[].Name' \
    --output table

log_success "Secrets Manager deployment completed"