#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# START JENKINS EC2 INSTANCE
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

init_common "47-start-jenkins"

require_commands aws

validate_aws_account

: "${JENKINS_INSTANCE_ID:?Configure JENKINS_INSTANCE_ID}"

log_info "Starting Jenkins EC2 instance"

log_info "Instance ID: ${JENKINS_INSTANCE_ID}"

aws ec2 start-instances \
    --instance-ids "${JENKINS_INSTANCE_ID}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}"

log_info "Waiting for Jenkins EC2 instance to start"

aws ec2 wait instance-running \
    --instance-ids "${JENKINS_INSTANCE_ID}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}"

log_info "Waiting for EC2 status checks"

aws ec2 wait instance-status-ok \
    --instance-ids "${JENKINS_INSTANCE_ID}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}"

log_info "Checking Jenkins instance details"

aws ec2 describe-instances \
    --instance-ids "${JENKINS_INSTANCE_ID}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}" \
    --query 'Reservations[].Instances[].{ID:InstanceId,State:State.Name,PublicIP:PublicIpAddress,PrivateIP:PrivateIpAddress}' \
    --output table

log_success "Jenkins EC2 instance started successfully"