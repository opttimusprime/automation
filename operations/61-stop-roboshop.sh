#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

init_common "61-stop-roboshop"

validate_aws_account

require_file "${SCRIPT_DIR}/46-stop-jenkins.sh"
require_file "${SCRIPT_DIR}/56-stop-sonarqube.sh"
require_file "${SCRIPT_DIR}/48-scale-down.sh"

log_separator
log_info "RoboShop Master Shutdown"
log_separator

echo "1. Stop Jenkins"
echo "2. Stop SonarQube"
echo "3. Scale down EKS worker nodes"
echo "4. Keep Bastion running"
echo ""

read -r -p "Type STOP to confirm shutdown: " CONFIRM

[[ "${CONFIRM}" == "STOP" ]] || die "Shutdown cancelled"

log_info "Step 1/3: Stopping Jenkins"

bash "${SCRIPT_DIR}/46-stop-jenkins.sh"

log_info "Step 2/3: Stopping SonarQube"

bash "${SCRIPT_DIR}/56-stop-sonarqube.sh"

log_info "Step 3/3: Scaling down EKS worker nodes"

bash "${SCRIPT_DIR}/48-scale-down.sh"

log_separator
log_success "All three shutdown scripts completed"
log_info "Bastion remains running"
log_separator
