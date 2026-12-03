#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# ROBOSHOP APPLICATION VALIDATION
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/06-kubernetes.sh"

init_common "43-validate-applications"

require_commands aws kubectl helm

validate_aws_account

: "${EKS_CLUSTER_NAME:?Configure EKS_CLUSTER_NAME}"

configure_kubeconfig "${EKS_CLUSTER_NAME}"

COMPONENTS=(
    mongodb
    redis
    mysql
    rabbitmq
    catalogue
    user
    cart
    shipping
    payment
    frontend
)

for component in "${COMPONENTS[@]}"; do

    log_separator

    log_info "Validating ${component}"

    kubectl get pods -n "${component}"

    kubectl wait \
        --for=condition=Ready \
        pods --all \
        -n "${component}" \
        --timeout=300s

    kubectl get svc -n "${component}"

    helm status "${component}" -n "${component}"

    log_success "${component} validation completed"

done

log_info "Checking persistent volume claims"

kubectl get pvc -A

log_info "Checking frontend ingress"

kubectl get ingress -n frontend

log_separator

log_success "RoboShop application validation completed"