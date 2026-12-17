#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# EKS AZ-SPECIFIC NODE GROUP SCALE DOWN
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/08-eks-scaling.sh"

init_common "48-scale-down"

require_commands aws

validate_aws_account

: "${EKS_CLUSTER_NAME:?Configure EKS_CLUSTER_NAME}"

validate_eks_scaling

discover_eks_nodegroups

# ============================================================
# WAIT FOR WORKER INSTANCE TERMINATION
# ============================================================

wait_for_zero_instances() {

    local group="$1"
    local asg
    local instance_count
    local desired
    local deadline=$((SECONDS + EKS_WAIT_TIMEOUT))

    asg="$(eks_aws describe-nodegroup \
        --cluster-name "${EKS_CLUSTER_NAME}" \
        --nodegroup-name "${group}" \
        --query 'nodegroup.resources.autoScalingGroups[].name' \
        --output text)" \
        || die "Unable to discover Auto Scaling group"

    [[ -n "${asg}" && "${asg}" != "None" &&
       "${asg}" != *[[:space:]]* ]] \
        || die "Expected exactly one Auto Scaling group for ${group}"

    while true; do

        instance_count="$(aws autoscaling describe-auto-scaling-groups \
            --auto-scaling-group-names "${asg}" \
            --profile "${AWS_PROFILE}" \
            --region "${AWS_REGION}" \
            --query 'AutoScalingGroups[0].length(Instances)' \
            --output text)" \
            || die "Unable to verify worker instances"

        desired="$(eks_aws describe-nodegroup \
            --cluster-name "${EKS_CLUSTER_NAME}" \
            --nodegroup-name "${group}" \
            --query 'nodegroup.scalingConfig.desiredSize' \
            --output text)" \
            || die "Unable to verify desired capacity"

        log_info "${group}: desired=${desired}, instances=${instance_count}"

        if [[ "${desired}" == "0" &&
              "${instance_count}" == "0" ]]; then

            log_success "${group}: zero worker instances"

            return 0

        fi

        (( SECONDS < deadline )) \
            || die "Timed out waiting for ${group} to scale down"

        sleep "${EKS_POLL_INTERVAL}"

    done
}

# ============================================================
# DISPLAY CONFIGURATION
# ============================================================

log_separator

log_info "EKS cluster: ${EKS_CLUSTER_NAME}"
log_info "AWS region: ${AWS_REGION}"

log_info "AZ-A: ${NODEGROUP_A} -> 0 nodes"
log_info "AZ-B: ${NODEGROUP_B} -> 0 nodes"

log_separator

show_eks_nodegroup "${NODEGROUP_A}"
show_eks_nodegroup "${NODEGROUP_B}"

log_warn "Scaling down will interrupt application availability"
log_warn "All EKS worker nodes will be terminated"

read -r -p "Type SCALE-DOWN to continue: " confirmation

[[ "${confirmation}" == "SCALE-DOWN" ]] \
    || die "Scale-down cancelled"

# ============================================================
# SCALE DOWN BOTH NODE GROUPS
# ============================================================

scale_eks_nodegroup "${NODEGROUP_A}" 0

scale_eks_nodegroup "${NODEGROUP_B}" 0

# ============================================================
# VERIFY WORKER INSTANCE TERMINATION
# ============================================================

wait_for_zero_instances "${NODEGROUP_A}"

wait_for_zero_instances "${NODEGROUP_B}"

# ============================================================
# FINAL VERIFICATION
# ============================================================

log_separator

show_eks_nodegroup "${NODEGROUP_A}"

show_eks_nodegroup "${NODEGROUP_B}"

log_separator

log_success "Both EKS node groups scaled down to zero"
log_success "No worker instances remain in either Auto Scaling group"

log_separator
