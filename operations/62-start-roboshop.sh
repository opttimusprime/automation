#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# ROBOSHOP MASTER STARTUP
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

init_common "62-start-roboshop"

validate_aws_account

# ============================================================
# VALIDATE REQUIRED SCRIPTS
# ============================================================

require_file "${SCRIPT_DIR}/49-scale-up.sh"
require_file "${SCRIPT_DIR}/47-start-jenkins.sh"
require_file "${SCRIPT_DIR}/57-start-sonarqube.sh"

# ============================================================
# DISPLAY STARTUP PLAN
# ============================================================

log_separator
log_info "RoboShop Master Startup"
log_separator

echo "1. Scale up EKS worker nodes"
echo "2. Start Jenkins"
echo "3. Start SonarQube"
echo "4. Keep Bastion running"
echo ""

read -r -p "Type START to confirm startup: " CONFIRM

[[ "${CONFIRM}" == "START" ]] \
    || die "Startup cancelled"

# ============================================================
# STEP 1: SCALE UP EKS
# ============================================================

log_separator
log_info "Step 1/3: Scaling up EKS worker nodes"

bash "${SCRIPT_DIR}/49-scale-up.sh"

log_success "EKS scale-up completed"

# ============================================================
# STEP 2: START JENKINS
# ============================================================

log_separator
log_info "Step 2/3: Starting Jenkins"

bash "${SCRIPT_DIR}/47-start-jenkins.sh"

log_success "Jenkins startup completed"

# ============================================================
# STEP 3: START SONARQUBE
# ============================================================

log_separator
log_info "Step 3/3: Starting SonarQube"

bash "${SCRIPT_DIR}/57-start-sonarqube.sh"

log_success "SonarQube startup completed"

# ============================================================
# STARTUP SUMMARY
# ============================================================

log_separator

log_success "All three startup scripts completed"

log_info "Jenkins: http://jenkins.optimusprime.uno:8080"
log_info "SonarQube: http://sonarqube.optimusprime.uno:9000"
log_info "RoboShop: https://dev.optimusprime.uno"
log_info "Grafana: https://grafana.optimusprime.uno"

log_info "Bastion remains running"

log_separator
