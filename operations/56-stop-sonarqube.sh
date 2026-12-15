#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# STOP SONARQUBE EC2 INSTANCE
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

# ---------------------------------------------
# Initialize Automation
# ---------------------------------------------

init_common "56-stop-sonarqube"

require_commands aws

validate_aws_account

# ---------------------------------------------
# Discover SonarQube EC2 Instance
# ---------------------------------------------

log_info "Discovering SonarQube EC2 instance"

log_info "Instance Name: ${SONARQUBE_INSTANCE_NAME}"

SONARQUBE_INSTANCE_ID="$(aws ec2 describe-instances \
    --filters \
        "Name=tag:Name,Values=${SONARQUBE_INSTANCE_NAME}" \
        "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[].Instances[].InstanceId' \
    --output text \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}")"

if [[ ! "${SONARQUBE_INSTANCE_ID}" =~ ^i-[0-9a-f]+$ ]]; then
    die "Expected exactly one SonarQube EC2 instance"
fi

log_success "Instance ID: ${SONARQUBE_INSTANCE_ID}"

# ---------------------------------------------
# Check Current Instance State
# ---------------------------------------------

INSTANCE_STATE="$(aws ec2 describe-instances \
    --instance-ids "${SONARQUBE_INSTANCE_ID}" \
    --query 'Reservations[0].Instances[0].State.Name' \
    --output text \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}")"

log_info "Current instance state: ${INSTANCE_STATE}"

if [[ "${INSTANCE_STATE}" == "stopped" ]]; then

    log_success "SonarQube EC2 instance is already stopped"

    exit 0

fi

# ---------------------------------------------
# Stop SonarQube EC2 Instance
# ---------------------------------------------

if [[ "${INSTANCE_STATE}" != "stopping" ]]; then

    log_info "Stopping SonarQube EC2 instance"

    aws ec2 stop-instances \
        --instance-ids "${SONARQUBE_INSTANCE_ID}" \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}"

fi

# ---------------------------------------------
# Wait for Instance to Stop
# ---------------------------------------------

log_info "Waiting for SonarQube EC2 instance to stop"

aws ec2 wait instance-stopped \
    --instance-ids "${SONARQUBE_INSTANCE_ID}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}"

# ---------------------------------------------
# Summary
# ---------------------------------------------

log_separator

log_success "SonarQube EC2 instance stopped successfully"

log_info "Instance ID: ${SONARQUBE_INSTANCE_ID}"
log_info "Instance Name: ${SONARQUBE_INSTANCE_NAME}"
log_info "Instance State: stopped"
log_info "Log file: ${LOG_FILE}"

log_separator
