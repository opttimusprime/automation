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
: "${EKS_NODEGROUP_NAME:?Configure EKS_NODEGROUP_NAME}"

log_info "EKS cluster: ${EKS_CLUSTER_NAME}"

log_info "Node group: ${EKS_NODEGROUP_NAME}"

log_warn "Scaling down will interrupt application availability"

read -r -p "Type SCALE-DOWN to continue: " confirmation

[[ "${confirmation}" == "SCALE-DOWN" ]] \
    || die "Scale-down cancelled"

log_info "Scaling EKS worker nodes down to zero"

aws eks update-nodegroup-config \
    --cluster-name "${EKS_CLUSTER_NAME}" \
    --nodegroup-name "${EKS_NODEGROUP_NAME}" \
    --scaling-config minSize=0,desiredSize=0 \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}"

log_info "Waiting for node group update"

aws eks wait nodegroup-active \
    --cluster-name "${EKS_CLUSTER_NAME}" \
    --nodegroup-name "${EKS_NODEGROUP_NAME}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}"

aws eks describe-nodegroup \
    --cluster-name "${EKS_CLUSTER_NAME}" \
    --nodegroup-name "${EKS_NODEGROUP_NAME}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}" \
    --query 'nodegroup.scalingConfig' \
    --output table

log_success "EKS node group scale-down configuration completed"