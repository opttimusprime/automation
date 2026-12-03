#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# STOP JENKINS EC2 INSTANCE
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

init_common "46-stop-jenkins"

require_commands aws

validate_aws_account

: "${JENKINS_INSTANCE_ID:?Configure JENKINS_INSTANCE_ID}"

log_info "Stopping Jenkins EC2 instance"

log_info "Instance ID: ${JENKINS_INSTANCE_ID}"

aws ec2 stop-instances \
    --instance-ids "${JENKINS_INSTANCE_ID}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}"

log_info "Waiting for Jenkins EC2 instance to stop"

aws ec2 wait instance-stopped \
    --instance-ids "${JENKINS_INSTANCE_ID}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}"

log_success "Jenkins EC2 instance stopped successfully"