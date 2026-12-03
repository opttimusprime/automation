#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# RABBITMQ APPLICATION DEPLOYMENT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/06-kubernetes.sh"

init_common "35-rabbitmq"

require_commands aws kubectl helm

validate_aws_account

: "${EKS_CLUSTER_NAME:?Configure EKS_CLUSTER_NAME}"

configure_kubeconfig "${EKS_CLUSTER_NAME}"

COMPONENT="rabbitmq"

NAMESPACE="rabbitmq"

CHART_DIR="${WORKSPACE_ROOT}/${COMPONENT}/helm"

VALUES_FILE="${CHART_DIR}/values-dev.yaml"

require_directory "${CHART_DIR}"

require_file "${VALUES_FILE}"

log_info "Starting RabbitMQ deployment"

helm_deploy "${COMPONENT}" \
    "${CHART_DIR}" \
    "${NAMESPACE}" \
    -f "${VALUES_FILE}"

log_info "Checking RabbitMQ resources"

kubectl get pods -n "${NAMESPACE}"

kubectl get svc -n "${NAMESPACE}"

kubectl get pvc -n "${NAMESPACE}"

log_success "RabbitMQ deployment completed"