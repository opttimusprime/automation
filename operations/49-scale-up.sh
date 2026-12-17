#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# EKS AZ-SPECIFIC NODE GROUP SCALE UP
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/06-kubernetes.sh"
source "${SCRIPT_DIR}/../utils/08-eks-scaling.sh"

init_common "49-scale-up"

require_commands aws kubectl

validate_aws_account

: "${EKS_CLUSTER_NAME:?Configure EKS_CLUSTER_NAME}"

validate_eks_scaling

discover_eks_nodegroups

# ============================================================
# WAIT FOR KUBERNETES WORKER NODES
# ============================================================

wait_for_ready_nodes() {

    local group="$1"
    local desired="$2"
    local ready_nodes
    local node_output
    local deadline=$((SECONDS + EKS_WAIT_TIMEOUT))

    log_info "Waiting for ${desired} Ready nodes in ${group}"

    while true; do

        if node_output="$(kubectl get nodes \
            -l "eks.amazonaws.com/nodegroup=${group}" \
            --no-headers \
            --request-timeout=15s)"; then

            ready_nodes="$(printf '%s\n' "${node_output}" |
                awk '$2 == "Ready" {count++} END {print count+0}')"

            log_info "${group}: Ready nodes ${ready_nodes}/${desired}"

            if (( ready_nodes >= desired )); then

                log_success "${group}: worker nodes Ready"

                return 0

            fi

        else

            log_warn "Unable to query Kubernetes nodes; retrying"

        fi

        (( SECONDS < deadline )) \
            || die "Timed out waiting for ${group}"

        sleep "${EKS_POLL_INTERVAL}"

    done
}

# ============================================================
# WAIT FOR APPLICATION WORKLOADS
# ============================================================

wait_for_workloads() {

    local workloads
    local workload
    local namespace
    local resource
    local deadline=$((SECONDS + EKS_WAIT_TIMEOUT))
    local remaining

    log_info "Discovering Deployments and StatefulSets"

    workloads="$(kubectl get deployments,statefulsets -A \
        -o custom-columns='NAMESPACE:.metadata.namespace,KIND:.kind,NAME:.metadata.name' \
        --no-headers)" \
        || die "Unable to discover Kubernetes workloads"

    [[ -n "${workloads}" ]] \
        || die "No Kubernetes workloads discovered"

    while read -r namespace kind workload; do

        [[ -n "${namespace}" && -n "${workload}" ]] \
            || continue

        resource="${kind,,}/${workload}"

        remaining=$((deadline - SECONDS))

        (( remaining > 0 )) \
            || die "Workload readiness timeout exceeded"

        log_info "Waiting for ${namespace}/${resource}"

        if ! kubectl rollout status "${resource}" \
            -n "${namespace}" \
            --timeout="${remaining}s"; then

            kubectl get pods -A || true

            die "Workload not ready: ${namespace}/${resource}"

        fi

    done <<< "${workloads}"

    log_success "Deployment and StatefulSet rollout checks passed"
}

# ============================================================
# DISPLAY SCALING CONFIGURATION
# ============================================================

log_separator

log_info "EKS cluster: ${EKS_CLUSTER_NAME}"
log_info "AWS region: ${AWS_REGION}"

log_info "AZ-A: ${NODEGROUP_A}"
log_info "AZ-A desired: ${EKS_NODEGROUP_A_DESIRED_SIZE}"

log_info "AZ-B: ${NODEGROUP_B}"
log_info "AZ-B desired: ${EKS_NODEGROUP_B_DESIRED_SIZE}"

log_info "Minimum per group: ${EKS_MIN_SIZE}"
log_info "Maximum per group: ${EKS_MAX_SIZE}"

log_separator

# ============================================================
# SCALE UP BOTH NODE GROUPS
# ============================================================

scale_eks_nodegroup \
    "${NODEGROUP_A}" \
    "${EKS_NODEGROUP_A_DESIRED_SIZE}"

scale_eks_nodegroup \
    "${NODEGROUP_B}" \
    "${EKS_NODEGROUP_B_DESIRED_SIZE}"

# ============================================================
# CONFIGURE KUBECONFIG
# ============================================================

configure_kubeconfig "${EKS_CLUSTER_NAME}"

# ============================================================
# WAIT FOR BOTH NODE GROUPS
# ============================================================

wait_for_ready_nodes \
    "${NODEGROUP_A}" \
    "${EKS_NODEGROUP_A_DESIRED_SIZE}"

wait_for_ready_nodes \
    "${NODEGROUP_B}" \
    "${EKS_NODEGROUP_B_DESIRED_SIZE}"

# ============================================================
# WAIT FOR APPLICATION WORKLOADS
# ============================================================

wait_for_workloads

# ============================================================
# FINAL VERIFICATION
# ============================================================

log_separator

show_eks_nodegroup "${NODEGROUP_A}"
show_eks_nodegroup "${NODEGROUP_B}"

log_info "Kubernetes worker nodes"

kubectl get nodes \
    -L eks.amazonaws.com/nodegroup,topology.kubernetes.io/zone

log_separator

log_info "Deployments and StatefulSets"

kubectl get deployments,statefulsets -A

log_separator

log_info "Application pods"

kubectl get pods -A

log_separator

log_info "Persistent Volume Claims"

kubectl get pvc -A

log_separator

log_info "EBS volume attachments"

kubectl get volumeattachments

log_separator

log_success "Both EKS node groups scaled up successfully"
log_success "Deployment and StatefulSet rollout checks completed"

log_separator
