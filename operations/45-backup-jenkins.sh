#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# JENKINS BACKUP AUTOMATION
# ============================================================

JENKINS_HOME="/var/lib/jenkins"

BACKUP_DIR="${1:-${HOME}/roboshop-backup/jenkins}"

TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

BACKUP_FILE="${BACKUP_DIR}/jenkins-home-${TIMESTAMP}.tar.gz"

umask 077

mkdir -p "${BACKUP_DIR}"

[[ -d "${JENKINS_HOME}" ]] || {
    echo "ERROR: Jenkins home directory not found"
    exit 1
}

sudo systemctl is-active --quiet jenkins

echo "Stopping Jenkins service"

sudo systemctl stop jenkins

trap 'sudo systemctl start jenkins' EXIT

echo "Creating Jenkins backup"

sudo tar -czf - -C / var/lib/jenkins > "${BACKUP_FILE}"

echo "Validating backup archive"

gzip -t "${BACKUP_FILE}"

echo "Generating SHA-256 checksum"

(
    cd "${BACKUP_DIR}"

    sha256sum "$(basename "${BACKUP_FILE}")" \
        > "$(basename "${BACKUP_FILE}").sha256"

    sha256sum -c "$(basename "${BACKUP_FILE}").sha256"
)

echo "Restarting Jenkins service"

sudo systemctl start jenkins

trap - EXIT

sudo systemctl is-active jenkins

echo "Jenkins backup completed successfully"

echo "Backup file: ${BACKUP_FILE}"

du -h "${BACKUP_FILE}"