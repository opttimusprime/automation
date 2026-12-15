#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# JENKINS BACKUP RESTORATION
# ============================================================

BACKUP_FILE="${1:?Provide Jenkins backup archive path}"

JENKINS_HOME="/var/lib/jenkins"

TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

OLD_HOME="${JENKINS_HOME}.before-restore-${TIMESTAMP}"

# ---------------------------------------------
# Validate Backup Files
# ---------------------------------------------

[[ -f "${BACKUP_FILE}" ]] || {
    echo "ERROR: Backup file not found"
    exit 1
}

BACKUP_FILE="$(realpath "${BACKUP_FILE}")"

[[ -f "${BACKUP_FILE}.sha256" ]] || {
    echo "ERROR: Backup checksum file not found"
    exit 1
}

echo "Validating SHA-256 checksum"

(
    cd "$(dirname "${BACKUP_FILE}")"

    sha256sum -c "$(basename "${BACKUP_FILE}").sha256"
)

echo "Validating Jenkins backup archive"

gzip -t "${BACKUP_FILE}"

# ---------------------------------------------
# Detect Archive Structure
# ---------------------------------------------

echo "Checking backup archive structure"

ARCHIVE_LIST="$(mktemp)"

trap 'rm -f "${ARCHIVE_LIST}"' EXIT

tar -tzf "${BACKUP_FILE}" > "${ARCHIVE_LIST}"

sed -n '1,15p' "${ARCHIVE_LIST}"

if grep -Fxq 'var/lib/jenkins/config.xml' "${ARCHIVE_LIST}"; then

    ARCHIVE_PREFIX="var/lib/jenkins"
    STRIP_COMPONENTS=3

elif grep -Fxq 'jenkins/config.xml' "${ARCHIVE_LIST}"; then

    ARCHIVE_PREFIX="jenkins"
    STRIP_COMPONENTS=1

else

    echo "ERROR: Unsupported Jenkins backup structure"
    exit 1

fi

# Reject unexpected archive paths

if ! awk -v prefix="${ARCHIVE_PREFIX}" '
    {
        if ($0 ~ /(^|\/)\.\.(\/|$)/ ||
            ($0 != prefix &&
             index($0, prefix "/") != 1)) {
            exit 1
        }
    }
' "${ARCHIVE_LIST}"; then

    echo "ERROR: Unexpected archive paths"
    exit 1

fi

echo "Detected archive structure: ${ARCHIVE_PREFIX}/"

# ---------------------------------------------
# Check Available Disk Space
# ---------------------------------------------

echo "Checking available disk space"

df -h /var/lib

echo "Ensure sufficient space for the extracted backup"
echo "and the existing Jenkins home directory."

# ---------------------------------------------
# Restoration Confirmation
# ---------------------------------------------

echo "============================================="
echo "Jenkins Restoration Summary"
echo "============================================="
echo "Backup: ${BACKUP_FILE}"
echo "Archive structure: ${ARCHIVE_PREFIX}/"
echo "Jenkins home: ${JENKINS_HOME}"
echo "Previous home: ${OLD_HOME}"
echo "============================================="

read -r -p "Type RESTORE to continue: " confirmation

[[ "${confirmation}" == "RESTORE" ]] || exit 1

# ---------------------------------------------
# Extract Backup into Staging Directory
# ---------------------------------------------

RESTORE_DIR="$(sudo mktemp -d /var/lib/jenkins-restore.XXXXXX)"

echo "Extracting Jenkins backup"

sudo tar -xzf "${BACKUP_FILE}" \
    --strip-components="${STRIP_COMPONENTS}" \
    -C "${RESTORE_DIR}"

sudo test -f "${RESTORE_DIR}/config.xml"

echo "Configuring Jenkins ownership"

sudo chown -R jenkins:jenkins "${RESTORE_DIR}"

sudo chmod 700 "${RESTORE_DIR}"

# ---------------------------------------------
# Stop Jenkins Service
# ---------------------------------------------

echo "Stopping Jenkins service"

sudo systemctl stop jenkins

# ---------------------------------------------
# Preserve Existing Jenkins Home
# ---------------------------------------------

echo "Preserving existing Jenkins home"

if [[ -d "${JENKINS_HOME}" ]]; then

    sudo mv "${JENKINS_HOME}" "${OLD_HOME}"

fi

# ---------------------------------------------
# Restore Jenkins Home
# ---------------------------------------------

echo "Restoring Jenkins home"

if ! sudo mv "${RESTORE_DIR}" "${JENKINS_HOME}"; then

    echo "ERROR: Unable to activate restored Jenkins home"

    if [[ -d "${OLD_HOME}" ]]; then
        sudo mv "${OLD_HOME}" "${JENKINS_HOME}"
    fi

    exit 1

fi

# ---------------------------------------------
# Restoration Summary
# ---------------------------------------------

echo "============================================="
echo "Jenkins backup restoration completed"
echo "Restored home: ${JENKINS_HOME}"
echo "Previous home: ${OLD_HOME}"
echo "Jenkins service remains stopped"
echo "============================================="

echo "Review migration configuration before starting Jenkins."
