#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# AWS ACCOUNT MIGRATION
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

init_common "09-account-migration"

validate_aws_account

MIGRATION_SCRIPT="${WORKSPACE_ROOT}/migrate-aws-account.sh"

require_file "${MIGRATION_SCRIPT}"

log_info "Starting AWS account migration utility"

bash "${MIGRATION_SCRIPT}" "$@" \
    || die "AWS account migration failed"

log_success "Account migration utility completed"