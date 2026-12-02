#!/usr/bin/env bash

# ============================================================
# KUBERNETES COMMON UTILITY
# ============================================================

# Configure EKS connectivity
configure_kubeconfig() {

    local cluster_name="$1"

    require_commands aws kubectl
    validate_aws_account

    log_info "Configuring EKS cluster: ${cluster_name}"

    aws eks update-kubeconfig \
        --name "${cluster_name}" \
        --region "${AWS_REGION}" \
        --profile "${AWS_PROFILE}" \
        || die "Kubeconfig configuration failed"

    kubectl get nodes \
        || die "Unable to connect to EKS cluster"

    log_success "EKS connectivity established"
}


# Create namespace if it does not exist
ensure_namespace() {

    local namespace="$1"

    log_info "Ensuring namespace: ${namespace}"

    kubectl create namespace "${namespace}" \
        --dry-run=client -o yaml |
        kubectl apply -f - \
        || die "Namespace creation failed"

    log_success "Namespace ready: ${namespace}"
}


# Apply Kubernetes manifest
kubernetes_apply() {

    local manifest="$1"
    shift

    require_file "${manifest}"

    log_info "Applying manifest: ${manifest}"

    kubectl apply -f "${manifest}" "$@" \
        || die "Kubernetes manifest deployment failed"

    log_success "Manifest applied successfully"
}


# Install or upgrade Helm release
helm_deploy() {

    local release="$1"
    local chart="$2"
    local namespace="$3"

    shift 3

    require_commands helm kubectl

    log_info "Deploying Helm release: ${release}"

    helm upgrade --install "${release}" "${chart}" \
        --namespace "${namespace}" \
        --create-namespace \
        --wait \
        --timeout 10m \
        "$@" \
        || die "Helm deployment failed: ${release}"

    log_success "Helm release deployed: ${release}"
}


# Wait for Kubernetes workload rollout
wait_for_rollout() {

    local namespace="$1"
    local workload="$2"

    log_info "Waiting for rollout: ${workload}"

    kubectl rollout status "${workload}" \
        --namespace "${namespace}" \
        --timeout=300s \
        || die "Rollout failed: ${workload}"

    log_success "Rollout completed: ${workload}"
}