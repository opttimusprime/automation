#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# STOP JENKINS EC2 INSTANCE
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

# ---------------------------------------------
# Initialize Automation
# ---------------------------------------------

init_common "46-stop-jenkins"

require_commands aws

validate_aws_account

# ---------------------------------------------
# Validate Configuration
# ---------------------------------------------

: "${JENKINS_INSTANCE_NAME:?Configure JENKINS_INSTANCE_NAME}"

# ---------------------------------------------
# Discover Jenkins EC2 Instance
# ---------------------------------------------

log_info "Discovering Jenkins EC2 instance"

log_info "Instance Name: ${JENKINS_INSTANCE_NAME}"

JENKINS_INSTANCE_ID="$(aws ec2 describe-instances \
    --filters \
        "Name=tag:Name,Values=${JENKINS_INSTANCE_NAME}" \
        "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[].Instances[].InstanceId' \
    --output text \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}")"

if [[ ! "${JENKINS_INSTANCE_ID}" =~ ^i-[0-9a-f]+$ ]]; then
    die "Expected exactly one Jenkins EC2 instance"
fi

log_success "Instance ID: ${JENKINS_INSTANCE_ID}"

# ---------------------------------------------
# Check Current Instance State
# ---------------------------------------------

INSTANCE_STATE="$(aws ec2 describe-instances \
    --instance-ids "${JENKINS_INSTANCE_ID}" \
    --query 'Reservations[0].Instances[0].State.Name' \
    --output text \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}")"

log_info "Current instance state: ${INSTANCE_STATE}"

# ---------------------------------------------
# Handle Instance State
# ---------------------------------------------

case "${INSTANCE_STATE}" in

    stopped)

        log_success "Jenkins EC2 instance is already stopped"

        exit 0
        ;;

    stopping)

        log_info "Jenkins EC2 instance is already stopping"
        ;;

    pending)

        log_info "Waiting for Jenkins EC2 instance to start"

        aws ec2 wait instance-running \
            --instance-ids "${JENKINS_INSTANCE_ID}" \
            --profile "${AWS_PROFILE}" \
            --region "${AWS_REGION}"

        INSTANCE_STATE="running"
        ;;

    running)

        log_info "Jenkins EC2 instance is running"
        ;;

    *)

        die "Unexpected instance state: ${INSTANCE_STATE}"
        ;;

esac

# ---------------------------------------------
# Stop Jenkins EC2 Instance
# ---------------------------------------------

if [[ "${INSTANCE_STATE}" == "running" ]]; then

    log_info "Stopping Jenkins EC2 instance"

    aws ec2 stop-instances \
        --instance-ids "${JENKINS_INSTANCE_ID}" \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}"

fi

# ---------------------------------------------
# Wait for Instance to Stop
# ---------------------------------------------

log_info "Waiting for Jenkins EC2 instance to stop"

aws ec2 wait instance-stopped \
    --instance-ids "${JENKINS_INSTANCE_ID}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}"

# ---------------------------------------------
# Summary
# ---------------------------------------------

log_separator

log_success "Jenkins EC2 instance stopped successfully"

log_info "Instance ID: ${JENKINS_INSTANCE_ID}"
log_info "Instance Name: ${JENKINS_INSTANCE_NAME}"
log_info "Instance State: stopped"
log_info "Log file: ${LOG_FILE}"

log_separator
