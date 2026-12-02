#!/usr/bin/env bash

# ---------------------------------------------
# RoboShop Centralized Logging Utility
# ---------------------------------------------

init_logger() {
    local script_name="${1:-automation}"
    local timestamp

    script_name="${script_name##*/}"
    script_name="${script_name%.sh}"

    timestamp="$(date '+%Y%m%d_%H%M%S')"

    if [[ -z "${LOG_DIR:-}" ]]; then
        printf 'ERROR: LOG_DIR is not configured\n' >&2
        return 1
    fi

    mkdir -p "$LOG_DIR" || return 1

    LOG_FILE="$(mktemp \
        "${LOG_DIR}/${script_name}_${timestamp}_XXXXXX.log")" \
        || return 1

    export LOG_FILE

    log_info "Logging initialized"
    log_info "Log file: ${LOG_FILE}"
}

write_log() {
    local level="$1"
    shift

    local timestamp
    local message

    timestamp="$(date '+%Y-%m-%d %H:%M:%S')"
    message="[${timestamp}] [${level}] $*"

    if [[ -z "${LOG_FILE:-}" ]]; then
        printf '%s\n' "$message" >&2
        return 1
    fi

    if [[ "$level" == "ERROR" || "$level" == "WARN" ]]; then
        printf '%s\n' "$message" | tee -a "$LOG_FILE" >&2
    else
        printf '%s\n' "$message" | tee -a "$LOG_FILE"
    fi
}

log_info() {
    write_log "INFO" "$@"
}

log_success() {
    write_log "SUCCESS" "$@"
}

log_warn() {
    write_log "WARN" "$@"
}

log_error() {
    write_log "ERROR" "$@"
}

log_separator() {
    log_info "============================================="
}

