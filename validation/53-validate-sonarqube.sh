#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# SONARQUBE INFRASTRUCTURE AND APPLICATION VALIDATION
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

# ---------------------------------------------
# Initialize Automation
# ---------------------------------------------

init_common "53-validate-sonarqube"

require_commands aws curl nslookup python3

validate_aws_account

aws_cli() {
    aws --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}" "$@"
}

# ---------------------------------------------
# SonarQube Configuration Summary
# ---------------------------------------------

log_separator
log_info "SonarQube Validation"
log_separator

log_info "Instance Name: ${SONARQUBE_INSTANCE_NAME}"
log_info "Hostname: ${SONARQUBE_HOSTNAME}"
log_info "URL: ${SONARQUBE_URL}"
log_info "State Bucket: ${TF_STATE_BUCKET}"
log_info "State Key: ${SONARQUBE_STATE_KEY}"

# ---------------------------------------------
# Validate Terraform State
# ---------------------------------------------

log_info "Checking SonarQube Terraform state"

aws_cli s3api head-object \
    --bucket "${TF_STATE_BUCKET}" \
    --key "${SONARQUBE_STATE_KEY}" \
    --expected-bucket-owner "${TARGET_AWS_ACCOUNT_ID}" \
    >/dev/null \
    || die "SonarQube Terraform state not found or inaccessible"

log_success "SonarQube Terraform state verified"

# ---------------------------------------------
# Discover SonarQube EC2 Instance
# ---------------------------------------------

log_info "Discovering SonarQube EC2 instance"

INSTANCE_IDS="$(aws_cli ec2 describe-instances \
    --filters \
        "Name=tag:Name,Values=${SONARQUBE_INSTANCE_NAME}" \
        "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[].Instances[].InstanceId' \
    --output text)" \
    || die "Unable to discover SonarQube instance"

INSTANCE_IDS="${INSTANCE_IDS//$'\r'/}"

[[ "${INSTANCE_IDS}" =~ ^i-[0-9a-f]+$ ]] \
    || die "Expected exactly one SonarQube instance: ${INSTANCE_IDS}"

INSTANCE_ID="${INSTANCE_IDS}"

log_success "SonarQube instance found: ${INSTANCE_ID}"

# ---------------------------------------------
# Retrieve EC2 Instance Details
# ---------------------------------------------

INSTANCE_STATE="$(aws_cli ec2 describe-instances \
    --instance-ids "${INSTANCE_ID}" \
    --query 'Reservations[0].Instances[0].State.Name' \
    --output text)"

INSTANCE_TYPE="$(aws_cli ec2 describe-instances \
    --instance-ids "${INSTANCE_ID}" \
    --query 'Reservations[0].Instances[0].InstanceType' \
    --output text)"

PRIVATE_IP="$(aws_cli ec2 describe-instances \
    --instance-ids "${INSTANCE_ID}" \
    --query 'Reservations[0].Instances[0].PrivateIpAddress' \
    --output text)"

PUBLIC_IP="$(aws_cli ec2 describe-instances \
    --instance-ids "${INSTANCE_ID}" \
    --query 'Reservations[0].Instances[0].PublicIpAddress' \
    --output text)"

INSTANCE_STATE="${INSTANCE_STATE//$'\r'/}"
INSTANCE_TYPE="${INSTANCE_TYPE//$'\r'/}"
PRIVATE_IP="${PRIVATE_IP//$'\r'/}"
PUBLIC_IP="${PUBLIC_IP//$'\r'/}"

log_info "Instance ID: ${INSTANCE_ID}"
log_info "Instance Type: ${INSTANCE_TYPE}"
log_info "Instance State: ${INSTANCE_STATE}"
log_info "Private IP: ${PRIVATE_IP}"
log_info "Public IP: ${PUBLIC_IP}"

[[ "${INSTANCE_STATE}" == "running" ]] \
    || die "SonarQube EC2 instance is not running"

[[ "${INSTANCE_TYPE}" == "${SONARQUBE_INSTANCE_TYPE}" ]] \
    || die "SonarQube instance type mismatch"

[[ -n "${PUBLIC_IP}" && "${PUBLIC_IP}" != "None" ]] \
    || die "SonarQube public IP is unavailable"

log_success "SonarQube EC2 instance configuration verified"

# ---------------------------------------------
# Validate EC2 Health Checks
# ---------------------------------------------

log_info "Checking EC2 system and instance health"

aws_cli ec2 wait instance-status-ok \
    --instance-ids "${INSTANCE_ID}" \
    || die "SonarQube EC2 health checks failed"

SYSTEM_STATUS="$(aws_cli ec2 describe-instance-status \
    --instance-ids "${INSTANCE_ID}" \
    --query 'InstanceStatuses[0].SystemStatus.Status' \
    --output text)"

INSTANCE_STATUS="$(aws_cli ec2 describe-instance-status \
    --instance-ids "${INSTANCE_ID}" \
    --query 'InstanceStatuses[0].InstanceStatus.Status' \
    --output text)"

SYSTEM_STATUS="${SYSTEM_STATUS//$'\r'/}"
INSTANCE_STATUS="${INSTANCE_STATUS//$'\r'/}"

[[ "${SYSTEM_STATUS}" == "ok" ]] \
    || die "EC2 system status check failed"

[[ "${INSTANCE_STATUS}" == "ok" ]] \
    || die "EC2 instance status check failed"

log_success "EC2 system status: ${SYSTEM_STATUS}"
log_success "EC2 instance status: ${INSTANCE_STATUS}"

# ---------------------------------------------
# Validate DNS Resolution
# ---------------------------------------------

log_info "Checking SonarQube DNS resolution"

nslookup "${SONARQUBE_HOSTNAME}" \
    || die "SonarQube DNS resolution failed"

DNS_IPS="$(python3 -c '
import socket
import sys

addresses = socket.getaddrinfo(
    sys.argv[1], None, socket.AF_INET
)

print("\n".join(sorted({
    item[4][0] for item in addresses
})))
' "${SONARQUBE_HOSTNAME}")" \
    || die "Unable to resolve SonarQube hostname"

DNS_IPS="${DNS_IPS//$'\r'/}"

log_info "Resolved DNS IP: ${DNS_IPS}"
log_info "Expected Public IP: ${PUBLIC_IP}"

[[ "${DNS_IPS}" == "${PUBLIC_IP}" ]] \
    || die "SonarQube DNS does not match EC2 public IP"

log_success "SonarQube DNS validation passed"

# ---------------------------------------------
# Validate SonarQube Application
# ---------------------------------------------

log_info "Checking SonarQube application availability"

SONAR_STATUS="UNKNOWN"
SONAR_VERSION="UNKNOWN"

MAX_ATTEMPTS=30
RETRY_INTERVAL=10

for ((attempt=1; attempt<=MAX_ATTEMPTS; attempt++)); do

    log_info "SonarQube health check: ${attempt}/${MAX_ATTEMPTS}"

    if API_RESPONSE="$(curl \
        --fail \
        --silent \
        --show-error \
        --connect-timeout 5 \
        --max-time 10 \
        "${SONARQUBE_URL}/api/system/status")"; then

        if SONAR_STATUS="$(printf '%s' "${API_RESPONSE}" \
            | python3 -c '
import json
import sys

print(json.load(sys.stdin).get("status", "UNKNOWN"))
')"; then

            SONAR_STATUS="${SONAR_STATUS//$'\r'/}"

            log_info "SonarQube status: ${SONAR_STATUS}"

            if [[ "${SONAR_STATUS}" == "UP" ]]; then

                SONAR_VERSION="$(printf '%s' "${API_RESPONSE}" \
                    | python3 -c '
import json
import sys

print(json.load(sys.stdin).get("version", "UNKNOWN"))
')"

                SONAR_VERSION="${SONAR_VERSION//$'\r'/}"

                break
            fi
        fi
    fi

    if (( attempt < MAX_ATTEMPTS )); then
        sleep "${RETRY_INTERVAL}"
    fi

done

[[ "${SONAR_STATUS}" == "UP" ]] \
    || die "SonarQube application is not UP"

[[ -n "${SONAR_VERSION}" && "${SONAR_VERSION}" != "UNKNOWN" ]] \
    || die "Unable to retrieve SonarQube version"

log_success "SonarQube application is UP"
log_success "SonarQube version: ${SONAR_VERSION}"

# ---------------------------------------------
# Final Validation Summary
# ---------------------------------------------

log_separator
log_success "SonarQube validation completed successfully"
log_separator

log_info "AWS Account: ${TARGET_AWS_ACCOUNT_ID}"
log_info "AWS Region: ${AWS_REGION}"
log_info "Instance ID: ${INSTANCE_ID}"
log_info "Instance Type: ${INSTANCE_TYPE}"
log_info "Instance State: ${INSTANCE_STATE}"
log_info "Private IP: ${PRIVATE_IP}"
log_info "Public IP: ${PUBLIC_IP}"
log_info "System Status: ${SYSTEM_STATUS}"
log_info "Instance Status: ${INSTANCE_STATUS}"
log_info "SonarQube Status: ${SONAR_STATUS}"
log_info "SonarQube Version: ${SONAR_VERSION}"
log_info "SonarQube URL: ${SONARQUBE_URL}"
log_info "Log File: ${LOG_FILE}"

log_separator
