#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# EKS NODE GROUP SCALE DOWN
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

init_common "48-scale-down"

require_commands aws

validate_aws_account

: "${EKS_CLUSTER_NAME:?Configure EKS_CLUSTER_NAME}"

WAIT_TIMEOUT=600
POLL_INTERVAL=15

# ============================================================
# DISCOVER NODE GROUP
# ============================================================

if [[ -z "${EKS_NODEGROUP_NAME:-}" ]]; then

    log_info "Discovering EKS node group"

    NODEGROUPS="$(aws eks list-nodegroups \
        --cluster-name "${EKS_CLUSTER_NAME}" \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}" \
        --query 'nodegroups[]' \
        --output text)"

    read -r -a NODEGROUP_ARRAY <<< "${NODEGROUPS}"

    if [[ "${#NODEGROUP_ARRAY[@]}" -ne 1 ||
          "${NODEGROUP_ARRAY[0]:-}" == "None" ]]; then
        die "Expected exactly one node group. Configure EKS_NODEGROUP_NAME explicitly."
    fi

    EKS_NODEGROUP_NAME="${NODEGROUP_ARRAY[0]}"

fi

# ============================================================
# DISPLAY CONFIGURATION
# ============================================================

log_separator

log_info "EKS cluster: ${EKS_CLUSTER_NAME}"
log_info "Node group: ${EKS_NODEGROUP_NAME}"
log_info "AWS region: ${AWS_REGION}"
log_info "Minimum nodes: 0"
log_info "Desired nodes: 0"

log_separator

log_warn "Scaling down will interrupt application availability"

read -r -p "Type SCALE-DOWN to continue: " confirmation

[[ "${confirmation}" == "SCALE-DOWN" ]] \
    || die "Scale-down cancelled"

# ============================================================
# SCALE DOWN NODE GROUP
# ============================================================

log_info "Scaling EKS worker nodes down to zero"

UPDATE_ID="$(aws eks update-nodegroup-config \
    --cluster-name "${EKS_CLUSTER_NAME}" \
    --nodegroup-name "${EKS_NODEGROUP_NAME}" \
    --scaling-config minSize=0,desiredSize=0 \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}" \
    --query 'update.id' \
    --output text)"

log_info "EKS update ID: ${UPDATE_ID}"

# ============================================================
# WAIT FOR NODE GROUP UPDATE
# ============================================================

log_info "Waiting for node group update"

DEADLINE=$((SECONDS + WAIT_TIMEOUT))

while true; do

    UPDATE_STATUS="$(aws eks describe-update \
        --name "${EKS_CLUSTER_NAME}" \
        --nodegroup-name "${EKS_NODEGROUP_NAME}" \
        --update-id "${UPDATE_ID}" \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}" \
        --query 'update.status' \
        --output text)"

    log_info "Update status: ${UPDATE_STATUS}"

    case "${UPDATE_STATUS}" in

        Successful)
            break
            ;;

        Failed|Cancelled)
            die "EKS node group update ${UPDATE_STATUS}"
            ;;

    esac

    if (( SECONDS >= DEADLINE )); then
        die "Timed out waiting for EKS node group update"
    fi

    sleep "${POLL_INTERVAL}"

done

# ============================================================
# VERIFY SCALING CONFIGURATION
# ============================================================

log_separator

aws eks describe-nodegroup \
    --cluster-name "${EKS_CLUSTER_NAME}" \
    --nodegroup-name "${EKS_NODEGROUP_NAME}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}" \
    --query 'nodegroup.scalingConfig' \
    --output table

log_success "EKS node group scale-down configuration completed"

log_separator
