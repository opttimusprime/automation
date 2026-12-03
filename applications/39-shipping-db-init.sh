#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# SHIPPING DATABASE INITIALIZATION
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/06-kubernetes.sh"

init_common "39-shipping-db-init"

require_commands aws kubectl

validate_aws_account

: "${EKS_CLUSTER_NAME:?Configure EKS_CLUSTER_NAME}"

configure_kubeconfig "${EKS_CLUSTER_NAME}"

NAMESPACE="mysql"

SA_FILE="${WORKSPACE_ROOT}/shipping/db-init/serviceaccount.yaml"
JOB_FILE="${WORKSPACE_ROOT}/shipping/db-init/job.yaml"

require_file "${SA_FILE}"
require_file "${JOB_FILE}"

ensure_namespace "${NAMESPACE}"

log_info "Configuring Shipping database initialization service account"

kubernetes_apply "${SA_FILE}" -n "${NAMESPACE}"

log_success "Shipping database initialization service account configured"

log_info "Starting Shipping database initialization"

kubernetes_apply "${JOB_FILE}" -n "${NAMESPACE}"

log_info "Waiting for database initialization to complete"

kubectl wait \
    --for=condition=complete \
    -f "${JOB_FILE}" \
    -n "${NAMESPACE}" \
    --timeout=600s

log_info "Checking Shipping database initialization job"

kubectl get jobs -n "${NAMESPACE}"

log_success "Shipping database initialization completed"