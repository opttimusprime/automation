
#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# JENKINS SERVICE AND API CONFIGURATION
# ============================================================

MODE="${1:-jenkins}"

case "${MODE}" in

    jenkins)

        JENKINS_HOME="/var/lib/jenkins"

        echo "Checking Jenkins installation"

        command -v java >/dev/null

        java -version

        echo "Configuring Jenkins service"

        sudo systemctl stop jenkins

        sudo chown -R jenkins:jenkins "${JENKINS_HOME}"

        sudo systemctl daemon-reload

        sudo systemctl enable jenkins

        sudo systemctl start jenkins

        sudo systemctl is-active jenkins

        echo "Jenkins service configuration completed"

        ;;

    bastion)

        JENKINS_URL="http://10.10.1.27:8080"

        CONFIG_DIR="${HOME}/.roboshop"

        CONFIG_FILE="${CONFIG_DIR}/jenkins.env"

        read -r -p "Jenkins username: " JENKINS_USER

        read -r -s -p "Jenkins API token: " JENKINS_API_TOKEN

        echo

        echo "Validating Jenkins API credentials"

        curl --fail --silent --show-error \
            --connect-timeout 10 \
            --user "${JENKINS_USER}:${JENKINS_API_TOKEN}" \
            "${JENKINS_URL}/whoAmI/api/json"

        echo

        umask 077

        mkdir -p "${CONFIG_DIR}"

        chmod 700 "${CONFIG_DIR}"

        {
            printf 'export JENKINS_URL=%q\n' "${JENKINS_URL}"
            printf 'export JENKINS_USER=%q\n' "${JENKINS_USER}"
            printf 'export JENKINS_API_TOKEN=%q\n' "${JENKINS_API_TOKEN}"
        } > "${CONFIG_FILE}"

        chmod 600 "${CONFIG_FILE}"

        echo "Jenkins API credentials configured successfully"

        ;;

    *)

        echo "Usage: $0 [jenkins|bastion]"

        exit 1

        ;;

esac
