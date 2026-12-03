#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "25-aws-load-balancer-controller"

validate_aws_account

COMPONENT_DIR="${TERRAFORM_ENV_ROOT}/platform/networking/aws-load-balancer-controller"

require_directory "${COMPONENT_DIR}"

log_info "Starting 25-aws-load-balancer-controller deployment"

terraform_deploy "${COMPONENT_DIR}"

log_success "25-aws-load-balancer-controller deployment completed"
