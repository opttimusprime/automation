#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# START SONARQUBE EC2 INSTANCE
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

init_common "57-start-sonarqube"

require_commands aws curl

validate_aws_account

# ---------------------------------------------
# Validate Configuration
# ---------------------------------------------

: "${SONARQUBE_INSTANCE_NAME:?Configure SONARQUBE_INSTANCE_NAME}"
: "${SONARQUBE_DOMAIN:?Configure SONARQUBE_DOMAIN}"
: "${SONARQUBE_HOSTNAME:?Configure SONARQUBE_HOSTNAME}"
: "${SONARQUBE_PORT:?Configure SONARQUBE_PORT}"

# ---------------------------------------------
# Discover SonarQube EC2 Instance
# ---------------------------------------------

log_info "Discovering SonarQube EC2 instance"

INSTANCE_IDS="$(aws ec2 describe-instances \
    --filters \
        "Name=tag:Name,Values=${SONARQUBE_INSTANCE_NAME}" \
        "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}" \
    --query 'Reservations[].Instances[].InstanceId' \
    --output text)"

read -r -a INSTANCE_ARRAY <<< "${INSTANCE_IDS}"

if [[ "${#INSTANCE_ARRAY[@]}" -ne 1 ]]; then
    die "Expected exactly one SonarQube EC2 instance"
fi

SONARQUBE_INSTANCE_ID="${INSTANCE_ARRAY[0]}"

[[ "${SONARQUBE_INSTANCE_ID}" == i-* ]] \
    || die "SonarQube EC2 instance not found"

log_success "SonarQube instance discovered"

log_info "Instance ID: ${SONARQUBE_INSTANCE_ID}"

# ---------------------------------------------
# Check Current Instance State
# ---------------------------------------------

INSTANCE_STATE="$(aws ec2 describe-instances \
    --instance-ids "${SONARQUBE_INSTANCE_ID}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}" \
    --query 'Reservations[0].Instances[0].State.Name' \
    --output text)"

log_info "Current instance state: ${INSTANCE_STATE}"

if [[ "${INSTANCE_STATE}" == "stopping" ]]; then

    log_info "Waiting for instance to stop"

    aws ec2 wait instance-stopped \
        --instance-ids "${SONARQUBE_INSTANCE_ID}" \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}"

    INSTANCE_STATE="stopped"

fi

# ---------------------------------------------
# Start SonarQube EC2 Instance
# ---------------------------------------------

case "${INSTANCE_STATE}" in

    stopped)

        log_info "Starting SonarQube EC2 instance"

        aws ec2 start-instances \
            --instance-ids "${SONARQUBE_INSTANCE_ID}" \
            --profile "${AWS_PROFILE}" \
            --region "${AWS_REGION}"
        ;;

    running|pending)

        log_info "Instance is already running or starting"
        ;;

    *)

        die "Unexpected instance state: ${INSTANCE_STATE}"
        ;;

esac

# ---------------------------------------------
# Wait for EC2 Readiness
# ---------------------------------------------

log_info "Waiting for SonarQube EC2 instance"

aws ec2 wait instance-running \
    --instance-ids "${SONARQUBE_INSTANCE_ID}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}"

log_info "Waiting for EC2 status checks"

aws ec2 wait instance-status-ok \
    --instance-ids "${SONARQUBE_INSTANCE_ID}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}"

log_success "SonarQube EC2 status checks passed"

# ---------------------------------------------
# Retrieve Current IP Addresses
# ---------------------------------------------

PUBLIC_IP="$(aws ec2 describe-instances \
    --instance-ids "${SONARQUBE_INSTANCE_ID}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}" \
    --query 'Reservations[0].Instances[0].PublicIpAddress' \
    --output text)"

PRIVATE_IP="$(aws ec2 describe-instances \
    --instance-ids "${SONARQUBE_INSTANCE_ID}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}" \
    --query 'Reservations[0].Instances[0].PrivateIpAddress' \
    --output text)"

[[ -n "${PUBLIC_IP}" && "${PUBLIC_IP}" != "None" ]] \
    || die "SonarQube public IP address not found"

[[ -n "${PRIVATE_IP}" && "${PRIVATE_IP}" != "None" ]] \
    || die "SonarQube private IP address not found"

log_info "Public IP: ${PUBLIC_IP}"
log_info "Private IP: ${PRIVATE_IP}"

# ---------------------------------------------
# Discover Route53 Public Hosted Zone
# ---------------------------------------------

log_info "Discovering Route53 public hosted zone"

ZONE_IDS="$(aws route53 list-hosted-zones \
    --profile "${AWS_PROFILE}" \
    --query "HostedZones[?Name=='${SONARQUBE_DOMAIN%.}.' && Config.PrivateZone==\`false\`].Id" \
    --output text)"

read -r -a ZONE_ARRAY <<< "${ZONE_IDS}"

if [[ "${#ZONE_ARRAY[@]}" -ne 1 ]]; then
    die "Expected exactly one matching public hosted zone"
fi

HOSTED_ZONE_ID="${ZONE_ARRAY[0]##*/}"

[[ -n "${HOSTED_ZONE_ID}" && "${HOSTED_ZONE_ID}" != "None" ]] \
    || die "Route53 hosted zone not found"

log_info "Hosted Zone ID: ${HOSTED_ZONE_ID}"

# ---------------------------------------------
# Check Existing Route53 A Record
# ---------------------------------------------

DNS_NAME="${SONARQUBE_HOSTNAME%.}."

CURRENT_DNS_IP="$(aws route53 list-resource-record-sets \
    --hosted-zone-id "${HOSTED_ZONE_ID}" \
    --profile "${AWS_PROFILE}" \
    --query "ResourceRecordSets[?Name=='${DNS_NAME}' && Type=='A'].ResourceRecords[].Value" \
    --output text)"

log_info "Current DNS IP: ${CURRENT_DNS_IP}"
log_info "Current EC2 public IP: ${PUBLIC_IP}"

# ---------------------------------------------
# Update Route53 DNS Record
# ---------------------------------------------

if [[ "${CURRENT_DNS_IP}" == "${PUBLIC_IP}" ]]; then

    log_success "Route53 DNS record is already correct"

else

    log_info "Updating SonarQube Route53 A record"

    CHANGE_BATCH="$(cat <<EOF
{
    "Comment": "Update RoboShop SonarQube public IP",
    "Changes": [
        {
            "Action": "UPSERT",
            "ResourceRecordSet": {
                "Name": "${DNS_NAME}",
                "Type": "A",
                "TTL": 60,
                "ResourceRecords": [
                    {
                        "Value": "${PUBLIC_IP}"
                    }
                ]
            }
        }
    ]
}
EOF
)"

    CHANGE_ID="$(aws route53 change-resource-record-sets \
        --hosted-zone-id "${HOSTED_ZONE_ID}" \
        --change-batch "${CHANGE_BATCH}" \
        --profile "${AWS_PROFILE}" \
        --query 'ChangeInfo.Id' \
        --output text)"

    log_info "Waiting for Route53 DNS update"

    aws route53 wait resource-record-sets-changed \
        --id "${CHANGE_ID##*/}" \
        --profile "${AWS_PROFILE}"

    log_success "Route53 DNS record updated successfully"

fi

# ---------------------------------------------
# Verify SonarQube Application Health
# ---------------------------------------------

log_info "Waiting for SonarQube application readiness"

SONARQUBE_READY=false

for attempt in $(seq 1 60); do

    if curl -fsS \
        --connect-timeout 5 \
        --max-time 10 \
        "http://${PUBLIC_IP}:${SONARQUBE_PORT}/api/system/status" \
        2>/dev/null \
        | grep -Eq '"status"[[:space:]]*:[[:space:]]*"UP"'; then

        SONARQUBE_READY=true
        break

    fi

    log_info "SonarQube readiness attempt: ${attempt}/60"

    sleep 10

done

# ---------------------------------------------
# Startup Summary
# ---------------------------------------------

log_separator

log_info "SonarQube Instance ID: ${SONARQUBE_INSTANCE_ID}"
log_info "Public IP: ${PUBLIC_IP}"
log_info "Private IP: ${PRIVATE_IP}"
log_info "Public URL: http://${SONARQUBE_HOSTNAME}:${SONARQUBE_PORT}"
log_info "Internal URL: http://${PRIVATE_IP}:${SONARQUBE_PORT}"

if [[ "${SONARQUBE_READY}" == "true" ]]; then

    log_success "SonarQube application is UP"
    log_success "SonarQube startup completed successfully"

else

    log_warn "EC2 startup and DNS configuration completed"
    log_warn "SonarQube application health could not be verified"
    log_warn "Check security group, Docker containers and application logs"

    exit 1

fi

log_info "Log file: ${LOG_FILE}"

log_separator
