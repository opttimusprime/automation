#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# ROBOSHOP MASTER DESTRUCTION SCRIPT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/utils/04-common.sh"
source "${SCRIPT_DIR}/utils/05-terraform.sh"

init_common "51-destroy"

require_commands aws terraform

validate_aws_account

COMPONENT="${1:-}"

case "${COMPONENT}" in

    jenkins)
        TF_DIR="${WORKSPACE_ROOT}/jenkins"
        ;;

    eks)
        TF_DIR="${TERRAFORM_ENV_ROOT}/eks"
        ;;

    vpc)
        TF_DIR="${VPC_DIR}"
        ;;

    k8s-workstation)
        TF_DIR="${WORKSTATION_DIR}"
        ;;

    aws-load-balancer-controller|external-dns)
        TF_DIR="${TERRAFORM_ENV_ROOT}/platform/networking/${COMPONENT}"
        ;;

    monitoring)
        TF_DIR="${TERRAFORM_ENV_ROOT}/platform/observability/monitoring-prometheus"
        ;;

    ebs-csi|storageclass)
        TF_DIR="${TERRAFORM_ENV_ROOT}/platform/storage/${COMPONENT}"
        ;;

    acm|cert-manager|ecr-repos|eso|cluster-secret-store)
        TF_DIR="${TERRAFORM_ENV_ROOT}/platform/security/${COMPONENT}"
        ;;

    shipping-db-init-irsa)
        TF_DIR="${TERRAFORM_ENV_ROOT}/platform/security/irsa/shipping-db-init"
        ;;

    secrets-mongodb|secrets-catalogue|secrets-user|secrets-mysql|secrets-rabbitmq)
        TF_DIR="${TERRAFORM_ENV_ROOT}/platform/security/secrets-manager/${COMPONENT#secrets-}"
        ;;

    *)
        echo "Usage: bash 51-destroy.sh <component>"
        echo ""
        echo "Examples:"
        echo "  bash 51-destroy.sh jenkins"
        echo "  bash 51-destroy.sh monitoring"
        echo "  bash 51-destroy.sh eks"
        echo "  bash 51-destroy.sh vpc"

        exit 1
        ;;

esac

require_directory "${TF_DIR}"

DESTROY_VARS=()

if [[ "${COMPONENT}" == "monitoring" ]]; then
    source "${SCRIPT_DIR}/config/02-dev.secrets.env"

    [[ -n "${TF_VAR_grafana_admin_password:-}" ]] \
        || die "Grafana admin password is not configured"

    export TF_VAR_grafana_admin_password

    DESTROY_VARS+=(
        "-var=remote_state_bucket=${TF_STATE_BUCKET}"
        "-var=aws_region=${AWS_REGION}"
    )
fi

log_separator

log_warn "WARNING: AWS resources will be permanently destroyed"

log_info "AWS Account: ${TARGET_AWS_ACCOUNT_ID}"
log_info "AWS Region: ${AWS_REGION}"
log_info "Component: ${COMPONENT}"
log_info "Terraform Directory: ${TF_DIR}"

read -r -p "Type DESTROY to continue: " confirmation

[[ "${confirmation}" == "DESTROY" ]] \
    || die "Destruction cancelled"

terraform_init "${TF_DIR}"

terraform_validate "${TF_DIR}"

PLAN_DIR="$(mktemp -d)"

trap 'rm -rf -- "${PLAN_DIR}"' EXIT

if command -v cygpath >/dev/null 2>&1; then
    PLAN_FILE="$(cygpath -am "${PLAN_DIR}")/destroy.tfplan"
else
    PLAN_FILE="${PLAN_DIR}/destroy.tfplan"
fi

log_info "Generating Terraform destruction plan"

terraform -chdir="${TF_DIR}" plan \
    -destroy \
    -input=false \
    -lock-timeout="${TF_LOCK_TIMEOUT:-60s}" \
    -var="aws_account_id=${TARGET_AWS_ACCOUNT_ID}" \
    "${DESTROY_VARS[@]}" \
    -out="${PLAN_FILE}"

log_warn "Review the destruction plan carefully"

read -r -p "Type YES to apply the destruction plan: " approval

[[ "${approval}" == "YES" ]] \
    || die "Destruction cancelled"

validate_aws_account

terraform -chdir="${TF_DIR}" apply \
    -input=false \
    -lock-timeout="${TF_LOCK_TIMEOUT:-60s}" \
    "${PLAN_FILE}"

log_separator

log_success "${COMPONENT} destruction completed"

log_separator
