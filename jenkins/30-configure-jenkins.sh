#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# JENKINS SERVICE CONFIGURATION
# ============================================================

JENKINS_HOME="/var/lib/jenkins"

echo "Checking Jenkins installation"

command -v java >/dev/null || {
    echo "ERROR: Java is not installed"
    exit 1
}

[[ -d "${JENKINS_HOME}" ]] || {
    echo "ERROR: Jenkins home directory not found"
    exit 1
}

echo "Checking Java version"

java -version

echo "Stopping Jenkins service"

sudo systemctl stop jenkins

echo "Configuring Jenkins directory ownership"

sudo chown -R jenkins:jenkins "${JENKINS_HOME}"

echo "Reloading systemd configuration"

sudo systemctl daemon-reload

echo "Enabling Jenkins service"

sudo systemctl enable jenkins

echo "Starting Jenkins service"

sudo systemctl start jenkins

echo "Checking Jenkins service status"

sudo systemctl is-active jenkins

echo "Jenkins service configuration completed successfully"