#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# JENKINS SERVICE VERIFICATION
# ============================================================

JENKINS_HOME="/var/lib/jenkins"
JENKINS_URL="${JENKINS_URL:-http://localhost:8080}"
TRIVY_TMP_DIR="${JENKINS_HOME}/trivy-tmp"

echo "Checking Java version"

java -version

echo "Checking Trivy version"

sudo -u jenkins -H bash -c \
    'cd /var/lib/jenkins && trivy --version'

echo "Checking Jenkins Docker access"

sudo -u jenkins -H docker ps

echo "Checking Jenkins home directory"

[[ -d "${JENKINS_HOME}" ]] || {
    echo "ERROR: Jenkins home directory not found"
    exit 1
}

echo "Checking Jenkins service status"

sudo systemctl is-active jenkins

echo "Checking Jenkins auto-start configuration"

sudo systemctl is-enabled jenkins

# ============================================================
# VERIFY TRIVY TEMPORARY STORAGE
# ============================================================

echo "Checking Trivy temporary directory"

sudo test -d "${TRIVY_TMP_DIR}" || {
    echo "ERROR: Trivy temporary directory not found"
    exit 1
}

echo "Checking Trivy temporary directory permissions"

sudo ls -ld "${TRIVY_TMP_DIR}"

sudo -u jenkins test -w "${TRIVY_TMP_DIR}" || {
    echo "ERROR: Jenkins cannot write to Trivy temporary directory"
    exit 1
}

echo "Checking Trivy temporary storage capacity"

df -h "${TRIVY_TMP_DIR}"

echo "Checking Trivy temporary filesystem type"

FILESYSTEM_TYPE=$(findmnt -n -o FSTYPE -T "${TRIVY_TMP_DIR}")

if [[ "${FILESYSTEM_TYPE}" == "tmpfs" || "${FILESYSTEM_TYPE}" == "ramfs" ]]; then
    echo "ERROR: Trivy temporary directory is RAM-backed"
    exit 1
fi

echo "Temporary filesystem type: ${FILESYSTEM_TYPE}"

echo "Checking Jenkins process TMPDIR configuration"

JENKINS_PID=$(systemctl show jenkins \
    --property=MainPID \
    --value)

if [[ ! "${JENKINS_PID}" =~ ^[1-9][0-9]*$ ]]; then
    echo "ERROR: Invalid Jenkins process ID"
    exit 1
fi

sudo cat "/proc/${JENKINS_PID}/environ" | \
    tr '\0' '\n' | \
    grep -Fx "TMPDIR=${TRIVY_TMP_DIR}" || {
        echo "ERROR: Jenkins TMPDIR configuration is incorrect"
        exit 1
    }

echo "SUCCESS: Trivy temporary storage verified"

# ============================================================
# VERIFY JENKINS HTTP AVAILABILITY
# ============================================================

echo "Checking Jenkins HTTP availability"

for ((attempt=1; attempt<=60; attempt++)); do

    if curl -fsS \
        --connect-timeout 5 \
        --max-time 10 \
        "${JENKINS_URL}/login" >/dev/null 2>&1; then

        echo "SUCCESS: Jenkins is accessible"
        echo "Jenkins URL: ${JENKINS_URL}"
        echo "Jenkins verification completed successfully"

        exit 0

    fi

    echo "Waiting for Jenkins: attempt ${attempt}/60"

    sleep 10

done

echo "ERROR: Jenkins availability check failed"

sudo journalctl -u jenkins -n 30 --no-pager

exit 1
