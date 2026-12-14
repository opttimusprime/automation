#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# EKS NODE GROUP SCALE UP
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/06-kubernetes.sh"

init_common "49-scale-up"

require_commands aws kubectl

validate_aws_account

: "${EKS_CLUSTER_NAME:?Configure EKS_CLUSTER_NAME}"

MIN_SIZE="${EKS_MIN_SIZE:-0}"
MAX_SIZE="${EKS_MAX_SIZE:-2}"
DESIRED_SIZE="${EKS_DESIRED_SIZE:-2}"

WAIT_TIMEOUT=600
POLL_INTERVAL=15

# ============================================================
# VALIDATE SCALING CONFIGURATION
# ============================================================

if [[ ! "${MIN_SIZE}" =~ ^[0-9]+$ ||
      ! "${MAX_SIZE}" =~ ^[0-9]+$ ||
      ! "${DESIRED_SIZE}" =~ ^[0-9]+$ ]]; then
    die "Scaling values must be non-negative integers"
fi

if (( MIN_SIZE > DESIRED_SIZE ||
      DESIRED_SIZE > MAX_SIZE ||
      DESIRED_SIZE < 1 )); then
    die "Invalid node group scaling configuration"
fi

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
log_info "Minimum nodes: ${MIN_SIZE}"
log_info "Maximum nodes: ${MAX_SIZE}"
log_info "Desired nodes: ${DESIRED_SIZE}"

log_separator

# ============================================================
# SCALE UP NODE GROUP
# ============================================================

log_info "Scaling up EKS worker nodes"

UPDATE_ID="$(aws eks update-nodegroup-config \
    --cluster-name "${EKS_CLUSTER_NAME}" \
    --nodegroup-name "${EKS_NODEGROUP_NAME}" \
    --scaling-config "minSize=${MIN_SIZE},maxSize=${MAX_SIZE},desiredSize=${DESIRED_SIZE}" \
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

log_success "Node group update completed"

# ============================================================
# CONFIGURE KUBECONFIG
# ============================================================

configure_kubeconfig "${EKS_CLUSTER_NAME}"

# ============================================================
# WAIT FOR KUBERNETES WORKER NODES
# ============================================================

log_info "Waiting for ${DESIRED_SIZE} worker nodes to become Ready"

DEADLINE=$((SECONDS + WAIT_TIMEOUT))

while true; do

    READY_NODES="$(kubectl get nodes \
        -l "eks.amazonaws.com/nodegroup=${EKS_NODEGROUP_NAME}" \
        --no-headers \
        --request-timeout=15s |
        awk '$2 == "Ready" {count++} END {print count+0}')"

    log_info "Ready worker nodes: ${READY_NODES}/${DESIRED_SIZE}"

    if (( READY_NODES >= DESIRED_SIZE )); then
        break
    fi

    if (( SECONDS >= DEADLINE )); then
        die "Timed out waiting for Kubernetes worker nodes"
    fi

    sleep "${POLL_INTERVAL}"

done

# ============================================================
# VERIFY NODES AND APPLICATION PODS
# ============================================================

log_separator

log_info "Kubernetes worker nodes"

kubectl get nodes -o wide

log_separator

log_info "Checking application pods"

kubectl get pods -A

log_separator

log_success "EKS node group scale-up completed"