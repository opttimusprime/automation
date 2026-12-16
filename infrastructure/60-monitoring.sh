#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "60-monitoring"

validate_aws_account

source "${SCRIPT_DIR}/../config/02-dev.secrets.env"

COMPONENT_DIR="${TERRAFORM_ENV_ROOT}/platform/observability/monitoring-prometheus"

require_directory "${COMPONENT_DIR}"

[[ -n "${TF_VAR_grafana_admin_password:-}" ]] \
    || die "Grafana admin password is not configured"

export TF_VAR_grafana_admin_password

log_info "Starting 60-monitoring deployment"

terraform_deploy "${COMPONENT_DIR}" \
    -var="remote_state_bucket=${TF_STATE_BUCKET}" \
    -var="aws_region=${AWS_REGION}"

log_success "60-monitoring deployment completed"
