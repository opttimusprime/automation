
#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# DESTROY SONARQUBE INFRASTRUCTURE
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

# ---------------------------------------------
# Initialize Automation
# ---------------------------------------------

init_common "58-destroy-sonarqube"

require_commands aws terraform tar gzip sha256sum

validate_aws_account

umask 077

# ---------------------------------------------
# Validate Configuration
# ---------------------------------------------

: "${SONARQUBE_DIR:?Configure SONARQUBE_DIR}"
: "${SONARQUBE_STATE_KEY:?Configure SONARQUBE_STATE_KEY}"
: "${SONARQUBE_BACKUP_DIR:?Configure SONARQUBE_BACKUP_DIR}"

require_directory "${SONARQUBE_DIR}"
require_file "${SONARQUBE_DIR}/backend.hcl"

# ---------------------------------------------
# Validate Backup Argument
# ---------------------------------------------

BACKUP_FILE="${1:-}"

if [[ -z "${BACKUP_FILE}" ]]; then

    echo "Usage:"
    echo "bash operations/58-destroy-sonarqube.sh <backup-file>"
    echo
    echo "Backup must be stored outside SonarQube EC2"

    exit 1

fi

require_file "${BACKUP_FILE}"
require_file "${BACKUP_FILE}.sha256"

[[ -s "${BACKUP_FILE}" ]] \
    || die "Backup archive is empty"

BACKUP_DIRECTORY="$(cd "$(dirname "${BACKUP_FILE}")" && pwd)"
BACKUP_FILENAME="$(basename "${BACKUP_FILE}")"

BACKUP_FILE="${BACKUP_DIRECTORY}/${BACKUP_FILENAME}"

# ---------------------------------------------
# Validate Backup Checksum
# ---------------------------------------------

log_info "Validating SonarQube backup checksum"

EXPECTED_HASH="$(awk 'NR==1 {print $1}' \
    "${BACKUP_FILE}.sha256")"

ACTUAL_HASH="$(sha256sum "${BACKUP_FILE}" \
    | awk '{print $1}')"

[[ "${EXPECTED_HASH}" =~ ^[a-fA-F0-9]{64}$ ]] \
    || die "Invalid SHA-256 checksum format"

[[ "${EXPECTED_HASH,,}" == "${ACTUAL_HASH,,}" ]] \
    || die "Backup checksum validation failed"

log_success "Backup checksum validation passed"

# ---------------------------------------------
# Validate Backup Archive
# ---------------------------------------------

log_info "Validating backup archive"

gzip -t "${BACKUP_FILE}" \
    || die "Backup archive is corrupted"

for member in \
    "./versions.txt" \
    "./sonarqube-db.dump" \
    "./sonarqube-extensions.tar.gz"; do

    tar -tzf "${BACKUP_FILE}" "${member}" >/dev/null \
        || die "Required backup component missing: ${member}"

    log_success "Backup component found: ${member}"

done

tar -xOzf "${BACKUP_FILE}" \
    ./sonarqube-extensions.tar.gz | gzip -t \
    || die "Extensions archive is corrupted"

log_success "Backup archive validation completed"

# ---------------------------------------------
# Destruction Summary
# ---------------------------------------------

log_separator

log_warn "SONARQUBE INFRASTRUCTURE DESTRUCTION"

log_info "AWS Account: ${TARGET_AWS_ACCOUNT_ID}"
log_info "AWS Region: ${AWS_REGION}"
log_info "Terraform Directory: ${SONARQUBE_DIR}"
log_info "State Bucket: ${TF_STATE_BUCKET}"
log_info "State Key: ${SONARQUBE_STATE_KEY}"
log_info "Backup File: ${BACKUP_FILE}"

log_warn "SonarQube EC2 and its local data may be permanently deleted"
log_warn "SonarQube security group and DNS record will be removed"
log_warn "Backup must be stored outside the SonarQube EC2 instance"
log_warn "Checksum validation does not guarantee successful restoration"

log_separator

read -r -p "Confirm external backup is safe. Type BACKUP-VERIFIED: " backup_confirmation

[[ "${backup_confirmation}" == "BACKUP-VERIFIED" ]] \
    || die "External backup confirmation failed"

# ---------------------------------------------
# Initialize Terraform Backend
# ---------------------------------------------

terraform_init "${SONARQUBE_DIR}"

# Explicitly select SonarQube state key

terraform -chdir="${SONARQUBE_DIR}" init \
    -reconfigure \
    -input=false \
    -backend-config=backend.hcl \
    -backend-config="bucket=${TF_STATE_BUCKET}" \
    -backend-config="region=${AWS_REGION}" \
    -backend-config="key=${SONARQUBE_STATE_KEY}" \
    -backend-config="allowed_account_ids=[\"${TARGET_AWS_ACCOUNT_ID}\"]"

terraform_validate "${SONARQUBE_DIR}"

# ---------------------------------------------
# Validate Terraform Workspace
# ---------------------------------------------

CURRENT_WORKSPACE="$(terraform \
    -chdir="${SONARQUBE_DIR}" workspace show)"

[[ "${CURRENT_WORKSPACE}" == "default" ]] \
    || die "Unexpected Terraform workspace: ${CURRENT_WORKSPACE}"

# ---------------------------------------------
# Create Temporary Plan Directory
# ---------------------------------------------

PLAN_DIR="$(mktemp -d)"

trap 'rm -rf -- "${PLAN_DIR}"' EXIT

if command -v cygpath >/dev/null 2>&1; then

    PLAN_FILE="$(cygpath -am "${PLAN_DIR}")/sonarqube-destroy.tfplan"

else

    PLAN_FILE="${PLAN_DIR}/sonarqube-destroy.tfplan"

fi

# ---------------------------------------------
# Generate Terraform Destroy Plan
# ---------------------------------------------

log_info "Generating SonarQube destruction plan"

terraform -chdir="${SONARQUBE_DIR}" plan \
    -destroy \
    -input=false \
    -lock-timeout="${TF_LOCK_TIMEOUT:-60s}" \
    -var="aws_account_id=${TARGET_AWS_ACCOUNT_ID}" \
    -var="project=${PROJECT_NAME}" \
    -var="environment=${ENVIRONMENT}" \
    -var="aws_region=${AWS_REGION}" \
    -var="instance_type=${SONARQUBE_INSTANCE_TYPE}" \
    -var="root_volume_size=${SONARQUBE_ROOT_VOLUME_SIZE}" \
    -var="key_name=${SONARQUBE_KEY_NAME}" \
    -var="domain_name=${SONARQUBE_DOMAIN}" \
    -out="${PLAN_FILE}"

# ---------------------------------------------
# Review Destruction Plan
# ---------------------------------------------

log_separator

log_warn "Review the Terraform destruction plan carefully"
log_warn "Only SonarQube resources should be destroyed"

terraform -chdir="${SONARQUBE_DIR}" show \
    -no-color "${PLAN_FILE}"

log_separator

read -r -p "Type DESTROY-SONARQUBE to continue: " confirmation

[[ "${confirmation}" == "DESTROY-SONARQUBE" ]] \
    || die "SonarQube destruction cancelled"

# ---------------------------------------------
# Revalidate AWS Account
# ---------------------------------------------

validate_aws_account

# ---------------------------------------------
# Apply Terraform Destroy Plan
# ---------------------------------------------

log_info "Applying SonarQube destruction plan"

terraform -chdir="${SONARQUBE_DIR}" apply \
    -input=false \
    -lock-timeout="${TF_LOCK_TIMEOUT:-60s}" \
    "${PLAN_FILE}"

# ---------------------------------------------
# Verify Remaining Terraform Resources
# ---------------------------------------------

log_info "Checking remaining Terraform resources"

terraform -chdir="${SONARQUBE_DIR}" state list

# ---------------------------------------------
# Destruction Summary
# ---------------------------------------------

log_separator

log_success "SonarQube destruction plan applied successfully"

log_info "Preserved backup: ${BACKUP_FILE}"
log_info "Preserved checksum: ${BACKUP_FILE}.sha256"
log_info "Log file: ${LOG_FILE}"

log_separator
