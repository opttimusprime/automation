#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# AWS ACCOUNT VALIDATION
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

init_common "08-validate-account"

require_commands aws terraform git

log_separator
log_info "Starting AWS account validation"

validate_aws_account

log_info "Checking AWS region accessibility"

aws ec2 describe-vpcs \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}" \
    --query 'Vpcs[].VpcId' \
    --output table \
    || die "Unable to access AWS region"

log_separator

log_success "AWS account validation completed"
log_info "AWS Account : ${TARGET_AWS_ACCOUNT_ID}"
log_info "AWS Region  : ${AWS_REGION}"
log_info "AWS Profile : ${AWS_PROFILE}"

log_separator