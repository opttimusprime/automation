#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "15-jenkins"

require_commands aws terraform

validate_aws_account

JENKINS_DIR="${WORKSPACE_ROOT}/jenkins"

require_directory "${JENKINS_DIR}"

log_info "Checking Jenkins key pair: ${JENKINS_KEY_NAME}"

if KEY_CHECK="$(aws ec2 describe-key-pairs \
    --key-names "${JENKINS_KEY_NAME}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}" 2>&1)"; then

    log_info "Jenkins key pair already exists"

elif [[ "${KEY_CHECK}" == *"InvalidKeyPair.NotFound"* ]]; then

    require_file "${JENKINS_PUBLIC_KEY}"

    log_info "Importing Jenkins public key"
    KEY_PATH="${JENKINS_PUBLIC_KEY}"
    if command -v cygpath >/dev/null 2>&1; then
        KEY_PATH="$(cygpath -m "${KEY_PATH}")"
    fi

    aws ec2 import-key-pair \
        --key-name "${JENKINS_KEY_NAME}" \
        --public-key-material "fileb://${KEY_PATH}" \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}" \
        || die "Jenkins key pair import failed"

else

    die "Unable to check Jenkins key pair: ${KEY_CHECK}"

fi

log_info "Starting Jenkins infrastructure deployment"

terraform_deploy "${JENKINS_DIR}"

log_success "Jenkins infrastructure deployment completed"
