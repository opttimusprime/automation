#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# MYSQL APPLICATION DEPLOYMENT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/06-kubernetes.sh"

init_common "34-mysql"

require_commands aws kubectl helm

validate_aws_account

: "${EKS_CLUSTER_NAME:?Configure EKS_CLUSTER_NAME}"

configure_kubeconfig "${EKS_CLUSTER_NAME}"

COMPONENT="mysql"

NAMESPACE="mysql"

CHART_DIR="${WORKSPACE_ROOT}/${COMPONENT}/helm"

VALUES_FILE="${CHART_DIR}/values-dev.yaml"

require_directory "${CHART_DIR}"

require_file "${VALUES_FILE}"

log_info "Starting MySQL deployment"

helm_deploy "${COMPONENT}" \
    "${CHART_DIR}" \
    "${NAMESPACE}" \
    -f "${VALUES_FILE}"

log_info "Checking MySQL resources"

kubectl get pods -n "${NAMESPACE}"

kubectl get svc -n "${NAMESPACE}"

kubectl get pvc -n "${NAMESPACE}"

log_success "MySQL deployment completed"