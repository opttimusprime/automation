#!/usr/bin/env bash

# ============================================================
# JENKINS COMMON UTILITY
# ============================================================

# Wait for Jenkins availability
wait_for_jenkins() {

    local jenkins_url="${1%/}"
    local max_attempts="${2:-60}"

    require_commands curl >&2 || return 1

    log_info "Waiting for Jenkins: ${jenkins_url}"

    for ((i=1; i<=max_attempts; i++)); do

        if curl -fsS \
            --connect-timeout 5 \
            --max-time 10 \
            "${jenkins_url}/login" \
            >/dev/null 2>&1; then

            log_success "Jenkins is available"
            return 0
        fi

        sleep 10
    done

    die "Jenkins availability check timed out"
}


# Start Jenkins service
start_jenkins() {

    require_commands sudo systemctl

    log_info "Starting Jenkins service"

    sudo systemctl start jenkins \
        || die "Unable to start Jenkins"

    log_success "Jenkins service started"
}


# Stop Jenkins service
stop_jenkins() {

    require_commands sudo systemctl

    log_info "Stopping Jenkins service"

    sudo systemctl stop jenkins \
        || die "Unable to stop Jenkins"

    log_success "Jenkins service stopped"
}


# Restart Jenkins service
restart_jenkins() {

    require_commands sudo systemctl

    log_info "Restarting Jenkins service"

    sudo systemctl restart jenkins \
        || die "Unable to restart Jenkins"

    log_success "Jenkins service restarted"
}


# Check Jenkins service status
check_jenkins_service() {

    require_commands systemctl

    systemctl is-active --quiet jenkins \
        || die "Jenkins service is not running"

    log_success "Jenkins service is running"
}


# Authenticated Jenkins API request
jenkins_api() {

    local endpoint="$1"
    shift

    require_commands curl

    [[ -n "${JENKINS_URL:-}" ]] \
        || die "JENKINS_URL is not configured"

    [[ -n "${JENKINS_USER:-}" ]] \
        || die "JENKINS_USER is not configured"

    [[ -n "${JENKINS_API_TOKEN:-}" ]] \
        || die "JENKINS_API_TOKEN is not configured"

    curl -fsS \
        --connect-timeout 10 \
        --max-time 60 \
        --user "${JENKINS_USER}:${JENKINS_API_TOKEN}" \
        "$@" \
        "${JENKINS_URL%/}/${endpoint#/}"
}