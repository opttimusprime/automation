#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# ROBOSHOP MASTER DEPLOYMENT
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/utils/04-common.sh"

init_common "50-deploy"

require_commands aws terraform bash

validate_aws_account

run_script() {

    local script="$1"

    require_file "${SCRIPT_DIR}/${script}"

    log_separator

    log_info "Executing: ${script}"

    bash "${SCRIPT_DIR}/${script}" \
        || die "Deployment failed: ${script}"

    log_success "Completed: ${script}"
}

deploy_infrastructure() {

    run_script validation/08-validate-account.sh

    run_script infrastructure/11-bootstrap.sh
    run_script infrastructure/12-vpc.sh
    run_script infrastructure/13-k8s-workstation.sh
    run_script infrastructure/14-eks.sh
    run_script infrastructure/15-jenkins.sh
    run_script infrastructure/16-eks-jenkins-access.sh
    run_script infrastructure/17-acm.sh
    run_script infrastructure/18-ecr-repos.sh
    run_script infrastructure/19-secrets-manager.sh
    run_script infrastructure/20-shipping-db-init-irsa.sh
    run_script infrastructure/21-eso.sh
    run_script infrastructure/22-cluster-secret-store.sh
    run_script infrastructure/23-ebs-csi.sh
    run_script infrastructure/24-storageclass.sh
    run_script infrastructure/25-aws-load-balancer-controller.sh
    run_script infrastructure/26-external-dns.sh

    run_script validation/27-validate-infrastructure.sh
    run_script validation/28-validate-platform.sh

    log_success "Infrastructure deployment completed"
}

deploy_applications() {

    run_script applications/32-mongodb.sh
    run_script applications/33-redis.sh
    run_script applications/34-mysql.sh
    run_script applications/35-rabbitmq.sh
    run_script applications/36-catalogue.sh
    run_script applications/37-user.sh
    run_script applications/38-cart.sh
    run_script applications/39-shipping-db-init.sh
    run_script applications/40-shipping.sh
    run_script applications/41-payment.sh
    run_script applications/42-frontend.sh

    run_script validation/43-validate-applications.sh
    run_script validation/44-validate-frontend.sh

    log_success "Application deployment completed"
}

validate_environment() {

    run_script validation/08-validate-account.sh
    run_script validation/27-validate-infrastructure.sh
    run_script validation/28-validate-platform.sh
    run_script validation/43-validate-applications.sh
    run_script validation/44-validate-frontend.sh

    log_success "Environment validation completed"
}

confirm_deployment() {

    log_warn "This operation will create or modify AWS resources"

    log_info "AWS Account: ${TARGET_AWS_ACCOUNT_ID}"

    log_info "AWS Region: ${AWS_REGION}"

    read -r -p "Type DEPLOY to continue: " confirmation

    [[ "${confirmation}" == "DEPLOY" ]] \
        || die "Deployment cancelled"
}

case "${1:-}" in

    infrastructure)

        confirm_deployment

        deploy_infrastructure
        ;;

    applications)

        confirm_deployment

        deploy_applications
        ;;

    validate)

        validate_environment
        ;;

    *)

        echo "Usage:"
        echo "  bash 50-deploy.sh infrastructure"
        echo "  bash 50-deploy.sh applications"
        echo "  bash 50-deploy.sh validate"

        exit 1
        ;;

esac

log_separator

log_success "Master deployment operation completed"

log_separator