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
: "${EKS_NODEGROUP_NAME:?Configure EKS_NODEGROUP_NAME}"

MIN_SIZE="${EKS_MIN_SIZE:-1}"
DESIRED_SIZE="${EKS_DESIRED_SIZE:-2}"

log_info "EKS cluster: ${EKS_CLUSTER_NAME}"

log_info "Node group: ${EKS_NODEGROUP_NAME}"

log_info "Minimum nodes: ${MIN_SIZE}"

log_info "Desired nodes: ${DESIRED_SIZE}"

log_info "Scaling up EKS worker nodes"

aws eks update-nodegroup-config \
    --cluster-name "${EKS_CLUSTER_NAME}" \
    --nodegroup-name "${EKS_NODEGROUP_NAME}" \
    --scaling-config "minSize=${MIN_SIZE},desiredSize=${DESIRED_SIZE}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}"

log_info "Waiting for node group update"

aws eks wait nodegroup-active \
    --cluster-name "${EKS_CLUSTER_NAME}" \
    --nodegroup-name "${EKS_NODEGROUP_NAME}" \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}"

configure_kubeconfig "${EKS_CLUSTER_NAME}"

log_info "Waiting for Kubernetes worker nodes"

kubectl wait \
    --for=condition=Ready \
    nodes \
    -l "eks.amazonaws.com/nodegroup=${EKS_NODEGROUP_NAME}" \
    --timeout=600s

kubectl get nodes -o wide

log_info "Checking application pods"

kubectl get pods -A

log_success "EKS node group scale-up completed"