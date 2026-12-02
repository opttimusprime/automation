#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# ACM CERTIFICATE MIGRATION
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

init_common "10-acm-migration"

require_commands aws

validate_aws_account

log_info "Checking ACM certificates in target account"

aws acm list-certificates \
    --profile "${AWS_PROFILE}" \
    --region "${AWS_REGION}" \
    --query 'CertificateSummaryList[].{Domain:DomainName,ARN:CertificateArn,Status:Status}' \
    --output table \
    || die "Unable to list ACM certificates"

log_info "Target account: ${TARGET_AWS_ACCOUNT_ID}"
log_info "Target region: ${AWS_REGION}"

log_info "New certificate provisioning: infrastructure/17-acm.sh"
log_info "Update frontend ingress ARN after certificate validation"

log_success "ACM migration readiness check completed"