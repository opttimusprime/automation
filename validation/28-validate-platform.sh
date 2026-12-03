#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# KUBERNETES PLATFORM VALIDATION
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/06-kubernetes.sh"

init_common "28-validate-platform"

require_commands aws kubectl helm

validate_aws_account

: "${EKS_CLUSTER_NAME:?Configure EKS_CLUSTER_NAME}"

configure_kubeconfig "${EKS_CLUSTER_NAME}"

log_info "Checking Kubernetes cluster connectivity"

kubectl cluster-info

log_info "Checking worker nodes"

kubectl get nodes -o wide

kubectl wait \
    --for=condition=Ready \
    nodes --all \
    --timeout=300s

log_info "Checking Kubernetes namespaces"

kubectl get namespaces

log_info "Checking platform pods"

kubectl get pods -A

log_info "Checking Kubernetes deployments"

kubectl get deployments -A

log_info "Checking StorageClasses"

kubectl get storageclass

log_info "Checking EBS CSI Driver"

kubectl get csidriver ebs.csi.aws.com

log_info "Checking ClusterSecretStore"

kubectl get clustersecretstore

kubectl wait \
    --for=condition=Ready \
    clustersecretstore --all \
    --timeout=300s

log_info "Checking IngressClasses"

kubectl get ingressclass

log_info "Checking installed Helm releases"

helm list -A

log_separator

log_success "Kubernetes platform validation completed"

log_separator