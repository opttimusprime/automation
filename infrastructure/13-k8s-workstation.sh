#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# KUBERNETES WORKSTATION DEPLOYMENT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "13-k8s-workstation"

require_commands aws terraform

validate_aws_account

require_file "${BASTION_PUBLIC_KEY}"

log_info "Checking Bastion key pair: ${BASTION_KEY_NAME}"

if KEY_CHECK="$(aws ec2 describe-key-pairs \
    --key-names "${BASTION_KEY_NAME}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}" 2>&1)"; then

    log_info "Bastion key pair already exists"

elif [[ "${KEY_CHECK}" == *"InvalidKeyPair.NotFound"* ]]; then

    log_info "Importing Bastion public key"

    aws ec2 import-key-pair \
        --key-name "${BASTION_KEY_NAME}" \
        --public-key-material "fileb://$(cygpath -m "${BASTION_PUBLIC_KEY}")" \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}" \
        || die "Bastion key pair import failed"

else

    die "Unable to check Bastion key pair: ${KEY_CHECK}"

fi

log_info "Starting Kubernetes workstation deployment"

terraform_deploy "${WORKSTATION_DIR}" \
    -var="key_name=${BASTION_KEY_NAME}"

log_success "Kubernetes workstation deployment completed"

terraform -chdir="${WORKSTATION_DIR}" output