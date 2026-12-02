#!/usr/bin/env bash

# ---------------------------------------------
# RoboShop Common Utility
# ---------------------------------------------

COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
COMMON_ROOT="$(dirname "$COMMON_DIR")"

# ---------------------------------------------
# Initialize Automation
# ---------------------------------------------

init_common() {
    local script_name="${1:-automation}"

    local config_file="${COMMON_ROOT}/config/01-dev.env"
    local logger_file="${COMMON_DIR}/03-logger.sh"

    if [[ ! -f "$config_file" ]]; then
        printf 'ERROR: Configuration file not found\n' >&2
        return 1
    fi

    if [[ ! -f "$logger_file" ]]; then
        printf 'ERROR: Logger file not found\n' >&2
        return 1
    fi

    source "$config_file" || return 1
    source "$logger_file" || return 1

    init_logger "$script_name" || return 1

    export AWS_PROFILE
    export AWS_REGION
    export AWS_DEFAULT_REGION="${AWS_REGION}"
    export AWS_PAGER=""

    log_separator
    log_info "Project: ${PROJECT_NAME}"
    log_info "Environment: ${ENVIRONMENT}"
    log_info "AWS Profile: ${AWS_PROFILE}"
    log_info "AWS Region: ${AWS_REGION}"
    log_info "Target Account: ${TARGET_AWS_ACCOUNT_ID}"
    log_separator

    log_success "Common utility initialized"
}

# ---------------------------------------------
# Validate Required Commands
# ---------------------------------------------

require_commands() {
    local cmd

    for cmd in "$@"; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            log_error "Required command not found: ${cmd}"
            return 1
        fi

        log_success "Command available: ${cmd}"
    done
}

# ---------------------------------------------
# Validate Required File
# ---------------------------------------------

require_file() {
    local file="$1"

    if [[ ! -f "$file" ]]; then
        log_error "Required file not found: ${file}"
        return 1
    fi

    log_success "File available: ${file}"
}

# ---------------------------------------------
# Validate Required Directory
# ---------------------------------------------

require_directory() {
    local directory="$1"

    if [[ ! -d "$directory" ]]; then
        log_error "Required directory not found: ${directory}"
        return 1
    fi

    log_success "Directory available: ${directory}"
}

# ---------------------------------------------
# Validate AWS Account
# ---------------------------------------------

validate_aws_account() {
    require_commands aws || return 1

    if [[ ! "${TARGET_AWS_ACCOUNT_ID:-}" =~ ^[0-9]{12}$ ]]; then
        log_error "Invalid target AWS account configuration"
        return 1
    fi

    local actual_account

    log_info "Validating AWS account identity"

    if ! actual_account="$(aws sts get-caller-identity \
        --query Account \
        --output text \
        --region "$AWS_REGION" \
        --profile "$AWS_PROFILE")"; then

        log_error "Unable to retrieve AWS account identity"
        return 1
    fi

    actual_account="${actual_account//$'\r'/}"

    log_info "Actual AWS Account: ${actual_account}"
    log_info "Expected AWS Account: ${TARGET_AWS_ACCOUNT_ID}"

    if [[ "$actual_account" == "$SOURCE_AWS_ACCOUNT_ID" ]]; then
        log_error "Execution blocked: Old AWS account detected"
        return 1
    fi

    if [[ "$actual_account" != "$TARGET_AWS_ACCOUNT_ID" ]]; then
        log_error "Execution blocked: AWS account mismatch"
        return 1
    fi

    log_success "Target AWS account validation passed"
}

# ---------------------------------------------
# Centralized Error Handling
# ---------------------------------------------

die() {
    log_error "$@" || true
    exit 1
}
