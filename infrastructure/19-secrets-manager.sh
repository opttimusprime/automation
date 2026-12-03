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

require_file "${SCRIPT_DIR}/../config/02-dev.secrets.env"

SECRETS_DIR="${TERRAFORM_ENV_ROOT}/platform/security/secrets-manager"

require_directory "${SECRETS_DIR}"

# Validate required configuration

REQUIRED_VARS=(
    MONGO_USERNAME
    MONGO_PASSWORD
    MONGO_REPLICA_SET_KEY
    MONGO_URL
    USER_MONGO_URL
    MYSQL_ROOT_PASSWORD
    RABBITMQ_USERNAME
    RABBITMQ_PASSWORD
)

for var in "${REQUIRED_VARS[@]}"; do
    [[ -n "${!var:-}" ]] || die "Missing required variable: ${var}"
done

# Terraform variable mappings

export TF_VAR_mongodb_root_username="${MONGO_USERNAME}"
export TF_VAR_mongodb_root_password="${MONGO_PASSWORD}"
export TF_VAR_mongodb_replicaset_key="${MONGO_REPLICA_SET_KEY}"

export TF_VAR_mysql_root_password="${MYSQL_ROOT_PASSWORD}"

export TF_VAR_rabbitmq_username="${RABBITMQ_USERNAME}"
export TF_VAR_rabbitmq_password="${RABBITMQ_PASSWORD}"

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

    case "${component}" in
        catalogue)
            export TF_VAR_mongo_url="${MONGO_URL}"
            ;;
        user)
            export TF_VAR_mongo_url="${USER_MONGO_URL}"
            ;;
        *)
            unset TF_VAR_mongo_url
            ;;
    esac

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
