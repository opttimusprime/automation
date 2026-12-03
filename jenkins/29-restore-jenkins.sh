#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# JENKINS BACKUP RESTORATION
# ============================================================

BACKUP_FILE="${1:?Provide Jenkins backup archive path}"

JENKINS_HOME="/var/lib/jenkins"

TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

[[ -f "${BACKUP_FILE}" ]] || {
    echo "ERROR: Backup file not found"
    exit 1
}

echo "Validating Jenkins backup archive"

gzip -t "${BACKUP_FILE}"

echo "Checking backup archive structure"

tar -tzf "${BACKUP_FILE}" | sed -n '1,15p'

echo "Expected archive structure: var/lib/jenkins/"

read -r -p "Type RESTORE to continue: " confirmation

[[ "${confirmation}" == "RESTORE" ]] || exit 1

echo "Stopping Jenkins service"

sudo systemctl stop jenkins

echo "Preserving existing Jenkins home"

if [[ -d "${JENKINS_HOME}" ]]; then

    sudo mv "${JENKINS_HOME}" \
        "${JENKINS_HOME}.before-restore-${TIMESTAMP}"

fi

echo "Restoring Jenkins backup"

sudo tar -xzf "${BACKUP_FILE}" -C /

echo "Configuring Jenkins ownership"

sudo chown -R jenkins:jenkins "${JENKINS_HOME}"

echo "Starting Jenkins service"

sudo systemctl start jenkins

sudo systemctl is-active jenkins

echo "Jenkins backup restoration completed"