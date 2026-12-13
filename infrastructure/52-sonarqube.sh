#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

# ---------------------------------------------
# Initialize Automation
# ---------------------------------------------

init_common "52-sonarqube"

require_commands aws terraform ssh-keygen

validate_aws_account

# ---------------------------------------------
# Validate SonarQube Repository
# ---------------------------------------------

require_directory "${SONARQUBE_DIR}"
require_file "${SONARQUBE_DIR}/backend.hcl"
require_file "${SONARQUBE_PUBLIC_KEY}"

# ---------------------------------------------
# SonarQube Configuration Summary
# ---------------------------------------------

log_separator
log_info "SonarQube Infrastructure Configuration"
log_separator

log_info "Repository: ${SONARQUBE_DIR}"
log_info "Instance Name: ${SONARQUBE_INSTANCE_NAME}"
log_info "Instance Type: ${SONARQUBE_INSTANCE_TYPE}"
log_info "Root Volume: ${SONARQUBE_ROOT_VOLUME_SIZE} GiB"
log_info "Key Pair: ${SONARQUBE_KEY_NAME}"
log_info "State Bucket: ${TF_STATE_BUCKET}"
log_info "State Key: ${SONARQUBE_STATE_KEY}"
log_info "SonarQube URL: ${SONARQUBE_URL}"

log_separator

# ---------------------------------------------
# Validate SonarQube Public Key
# ---------------------------------------------

ssh-keygen -l -f "${SONARQUBE_PUBLIC_KEY}" \
    || die "Invalid SonarQube public key"

log_success "SonarQube public key validation passed"

# ---------------------------------------------
# Verify or Import SonarQube Key Pair
# ---------------------------------------------

log_info "Checking SonarQube key pair: ${SONARQUBE_KEY_NAME}"

if KEY_CHECK="$(aws ec2 describe-key-pairs \
    --key-names "${SONARQUBE_KEY_NAME}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}" 2>&1)"; then

    log_info "SonarQube key pair already exists"

    AWS_PUBLIC_KEY="$(aws ec2 describe-key-pairs \
        --key-names "${SONARQUBE_KEY_NAME}" \
        --include-public-key \
        --query 'KeyPairs[0].PublicKey' \
        --output text \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}")" \
        || die "Unable to retrieve AWS public key"

    LOCAL_KEY="$(awk 'NR==1 {print $1, $2}' \
        "${SONARQUBE_PUBLIC_KEY}")"

    REMOTE_KEY="$(printf '%s\n' "${AWS_PUBLIC_KEY}" \
        | awk 'NR==1 {print $1, $2}')"

    if [[ "${LOCAL_KEY}" != "${REMOTE_KEY}" ]]; then
        die "Existing AWS key pair does not match local public key"
    fi

    log_success "Existing SonarQube key pair verified"

elif [[ "${KEY_CHECK}" == *"InvalidKeyPair.NotFound"* ]]; then

    log_info "Importing SonarQube public key"

    KEY_PATH="${SONARQUBE_PUBLIC_KEY}"

    if command -v cygpath >/dev/null 2>&1; then
        KEY_PATH="$(cygpath -m "${KEY_PATH}")"
    fi

    aws ec2 import-key-pair \
        --key-name "${SONARQUBE_KEY_NAME}" \
        --public-key-material "fileb://${KEY_PATH}" \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}" \
        || die "SonarQube key pair import failed"

    log_success "SonarQube key pair imported successfully"

else

    die "Unable to check SonarQube key pair: ${KEY_CHECK}"

fi

# ---------------------------------------------
# Deploy SonarQube Infrastructure
# ---------------------------------------------

log_info "Starting SonarQube infrastructure deployment"

terraform_deploy "${SONARQUBE_DIR}" \
    -var="project=${PROJECT_NAME}" \
    -var="environment=${ENVIRONMENT}" \
    -var="aws_region=${AWS_REGION}" \
    -var="instance_type=${SONARQUBE_INSTANCE_TYPE}" \
    -var="root_volume_size=${SONARQUBE_ROOT_VOLUME_SIZE}" \
    -var="key_name=${SONARQUBE_KEY_NAME}" \
    -var="domain_name=${SONARQUBE_DOMAIN}"

# ---------------------------------------------
# Deployment Summary
# ---------------------------------------------

log_separator
log_success "SonarQube infrastructure deployment completed"
log_info "SonarQube URL: ${SONARQUBE_URL}"
log_info "Log file: ${LOG_FILE}"
log_separator
