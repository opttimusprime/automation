#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# JENKINS SERVICE VERIFICATION
# ============================================================

JENKINS_HOME="/var/lib/jenkins"
JENKINS_URL="${JENKINS_URL:-http://localhost:8080}"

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