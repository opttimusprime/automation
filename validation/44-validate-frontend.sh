#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# ROBOSHOP FRONTEND VALIDATION
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

init_common "44-validate-frontend"

require_commands curl

: "${FRONTEND_URL:?Configure FRONTEND_URL}"

log_info "Validating RoboShop frontend"

log_info "Frontend URL: ${FRONTEND_URL}"

for ((attempt=1; attempt<=30; attempt++)); do

    if curl -fsSL \
        --connect-timeout 5 \
        --max-time 15 \
        "${FRONTEND_URL}" >/dev/null; then

        log_success "Frontend is accessible"

        log_success "Frontend validation completed"

        exit 0

    fi

    log_warn "Waiting for frontend: attempt ${attempt}/30"

    sleep 10

done

die "Frontend availability check failed"