#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# JENKINS AND SONARQUBE INTEGRATION CONFIGURATION
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"


# ---------------------------------------------
# Initialize Automation
# ---------------------------------------------

init_common "54-configure-sonarqube"

require_commands aws curl python3 stat

validate_aws_account

MODE="${1:---verify}"

[[ "${MODE}" == "--verify" ]] ||
    die "Currently supported mode: --verify"

# ---------------------------------------------
# AWS CLI Wrapper
# ---------------------------------------------

aws_cli() {
    aws --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}" "$@"
}

# ---------------------------------------------
# Discover EC2 Private IP
# ---------------------------------------------

discover_private_ip() {

    local instance_name="$1"
    local private_ip

    private_ip="$(aws_cli ec2 describe-instances \
        --filters \
        "Name=tag:Name,Values=${instance_name}" \
        "Name=instance-state-name,Values=running" \
        --query 'Reservations[].Instances[].PrivateIpAddress' \
        --output text)" || return 1

    private_ip="${private_ip//$'\r'/}"

    python3 -c '
import ipaddress
import sys

address = ipaddress.IPv4Address(sys.argv[1])
print(address)
' "${private_ip}"
}

# ---------------------------------------------
# Discover Jenkins and SonarQube
# ---------------------------------------------

log_separator
log_info "Discovering Jenkins and SonarQube instances"
log_separator

JENKINS_PRIVATE_IP="$(discover_private_ip \
    "${JENKINS_INSTANCE_NAME}")" ||
    die "Unable to discover Jenkins private IP"

SONARQUBE_PRIVATE_IP="$(discover_private_ip \
    "${SONARQUBE_INSTANCE_NAME}")" ||
    die "Unable to discover SonarQube private IP"

log_success "Jenkins private IP: ${JENKINS_PRIVATE_IP}"
log_success "SonarQube private IP: ${SONARQUBE_PRIVATE_IP}"

# ---------------------------------------------
# Load Authentication Files
# ---------------------------------------------

log_info "Checking authentication files"

for auth_file in \
    "${JENKINS_AUTH_FILE}" \
    "${SONARQUBE_AUTH_FILE}"; do

    require_file "${auth_file}" ||
        die "Authentication file missing"

    [[ -O "${auth_file}" ]] ||
        die "Invalid authentication file ownership"

    [[ "$(stat -c '%a' "${auth_file}")" == "600" ]] ||
        die "Authentication file must have 600 permissions"

done

source "${JENKINS_AUTH_FILE}"
source "${SONARQUBE_AUTH_FILE}"

[[ -n "${JENKINS_USER:-}" ]] ||
    die "Jenkins username is missing"

[[ -n "${JENKINS_API_TOKEN:-}" ]] ||
    die "Jenkins API token is missing"

[[ -n "${SONARQUBE_API_TOKEN:-}" ]] ||
    die "SonarQube API token is missing"

log_success "Authentication files loaded"

# ---------------------------------------------
# Configure Dynamic Private URLs
# ---------------------------------------------

JENKINS_URL="http://${JENKINS_PRIVATE_IP}:${JENKINS_PORT}"

SONARQUBE_PRIVATE_URL="http://${SONARQUBE_PRIVATE_IP}:${SONARQUBE_PORT}"

EXPECTED_WEBHOOK_URL="${JENKINS_URL}${SONARQUBE_WEBHOOK_PATH}"

log_info "Jenkins URL: ${JENKINS_URL}"
log_info "SonarQube URL: ${SONARQUBE_PRIVATE_URL}"
log_info "Expected webhook: ${EXPECTED_WEBHOOK_URL}"


jenkins_api() {

    local endpoint="$1"
    shift

    curl --fail --silent --show-error \
        --connect-timeout 10 \
        --max-time 60 \
        --user "${JENKINS_USER}:${JENKINS_API_TOKEN}" \
        "$@" \
        "${JENKINS_URL%/}/${endpoint#/}"
}


# ---------------------------------------------
# SonarQube API Wrapper
# ---------------------------------------------

sonarqube_api() {

    local endpoint="$1"
    shift

    curl --fail --silent --show-error \
        --connect-timeout 10 \
        --max-time 60 \
        --header "Authorization: Bearer ${SONARQUBE_API_TOKEN}" \
        "$@" \
        "${SONARQUBE_PRIVATE_URL%/}/${endpoint#/}"
}

# ---------------------------------------------
# Validate Jenkins Authentication
# ---------------------------------------------

log_info "Validating Jenkins API authentication"

JENKINS_AUTH_RESPONSE="$(jenkins_api \
    "whoAmI/api/json")" ||
    die "Jenkins API authentication failed"

printf '%s' "${JENKINS_AUTH_RESPONSE}" |
    python3 -c '
import json
import sys

data = json.load(sys.stdin)

if data.get("authenticated") is not True:
    sys.exit(1)

if data.get("anonymous") is not False:
    sys.exit(1)
' || die "Invalid Jenkins authentication"

log_success "Jenkins API authentication passed"

# ---------------------------------------------
# Validate SonarQube Authentication
# ---------------------------------------------

log_info "Validating SonarQube API authentication"

SONAR_AUTH_RESPONSE="$(sonarqube_api \
    "api/authentication/validate")" ||
    die "SonarQube API authentication failed"

printf '%s' "${SONAR_AUTH_RESPONSE}" |
    python3 -c '
import json
import sys

if json.load(sys.stdin).get("valid") is not True:
    sys.exit(1)
' || die "Invalid SonarQube API token"

log_success "SonarQube API authentication passed"

# ---------------------------------------------
# Verify SonarQube Application Health
# ---------------------------------------------

log_info "Checking SonarQube application health"

SONAR_HEALTH="$(sonarqube_api \
    "api/system/status")" ||
    die "Unable to retrieve SonarQube status"

printf '%s' "${SONAR_HEALTH}" |
    python3 -c '
import json
import sys

data = json.load(sys.stdin)

if data.get("status") != "UP":
    sys.exit(1)
' || die "SonarQube application is not UP"

log_success "SonarQube application is UP"

# ---------------------------------------------
# Verify Jenkins SonarQube Scanner Plugin
# ---------------------------------------------

log_info "Checking SonarQube Scanner plugin"

PLUGIN_RESPONSE="$(jenkins_api \
    "pluginManager/api/json?depth=1")" ||
    die "Unable to retrieve Jenkins plugins"

PLUGIN_VERSION="$(printf '%s' "${PLUGIN_RESPONSE}" |
    python3 -c '
import json
import sys

plugins = json.load(sys.stdin)["plugins"]

for plugin in plugins:
    if plugin.get("shortName") == sys.argv[1]:
        if plugin.get("active") and plugin.get("enabled"):
            print(plugin["version"])
            sys.exit(0)

sys.exit(1)
' "${SONARQUBE_JENKINS_PLUGIN_ID}")" ||
    die "SonarQube Scanner plugin missing or inactive"

log_success "SonarQube Scanner plugin: ${PLUGIN_VERSION}"

# ---------------------------------------------
# Verify Jenkins Integration Configuration
# ---------------------------------------------

log_info "Checking Jenkins SonarQube configuration"

GROOVY_SCRIPT="$(cat <<'GROOVY'
import jenkins.model.Jenkins
import hudson.plugins.sonar.SonarGlobalConfiguration
import hudson.plugins.sonar.SonarRunnerInstallation
import hudson.tools.InstallSourceProperty
import com.cloudbees.plugins.credentials.SystemCredentialsProvider
import groovy.json.JsonOutput

def jenkins = Jenkins.get()

def servers = SonarGlobalConfiguration.get()
    .getInstallations().collect { server ->

    [
        name: server.getName(),
        url: server.getServerUrl(),
        credentialId: server.getCredentialsId(),
        webhookSecretId: server.getWebhookSecretId()
    ]
}

def descriptor = jenkins.getDescriptorByType(
    SonarRunnerInstallation.DescriptorImpl.class
)

def scanners = descriptor.getInstallations().collect { scanner ->

    def versions = []

    scanner.getProperties().each { property ->

        if (property instanceof InstallSourceProperty) {

            property.installers.each { installer ->

                if (installer.class.simpleName == "SonarRunnerInstaller") {
                    versions.add(installer.id)
                }
            }
        }
    }

    [
        name: scanner.name,
        versions: versions
    ]
}

def credentials = SystemCredentialsProvider.getInstance()
    .getCredentials().collect { credential ->

    [
        id: credential.id,
        type: credential.class.simpleName
    ]
}

println(JsonOutput.toJson([
    servers: servers,
    scanners: scanners,
    credentials: credentials
]))
GROOVY
)"

JENKINS_CONFIG_RESPONSE="$(jenkins_api \
    "scriptText" \
    --request POST \
    --data-urlencode "script=${GROOVY_SCRIPT}")" ||
    die "Unable to retrieve Jenkins integration configuration"

printf '%s' "${JENKINS_CONFIG_RESPONSE}" |
    python3 -c '
import json
import sys

data = json.load(sys.stdin)

server_name = sys.argv[1]
server_url = sys.argv[2]
scanner_name = sys.argv[3]
scanner_version = sys.argv[4]
token_id = sys.argv[5]
webhook_secret_id = sys.argv[6]

def fail(message):
    print(message, file=sys.stderr)
    sys.exit(1)

servers = [
    server for server in data["servers"]
    if server["name"] == server_name
]

if len(servers) != 1:
    fail("Expected exactly one matching SonarQube server")

server = servers[0]

if server["url"].rstrip("/") != server_url.rstrip("/"):
    fail("SonarQube server URL mismatch")

if server["credentialId"] != token_id:
    fail("SonarQube analysis credential ID mismatch")

if server["webhookSecretId"] != webhook_secret_id:
    fail("SonarQube webhook secret ID mismatch")

scanners = [
    scanner for scanner in data["scanners"]
    if scanner["name"] == scanner_name
]

if len(scanners) != 1:
    fail("Expected exactly one matching scanner")

if scanner_version not in scanners[0]["versions"]:
    fail("SonarQube scanner version mismatch")

for credential_id in [token_id, webhook_secret_id]:

    matches = [
        credential for credential in data["credentials"]
        if credential["id"] == credential_id
        and credential["type"] == "StringCredentialsImpl"
    ]

    if len(matches) != 1:
        fail("Missing or invalid credential: " + credential_id)

' "${SONARQUBE_SERVER_NAME}" \
  "${SONARQUBE_PRIVATE_URL}" \
  "${SONARQUBE_SCANNER_NAME}" \
  "${SONARQUBE_SCANNER_VERSION}" \
  "${SONARQUBE_TOKEN_CREDENTIAL_ID}" \
  "${SONARQUBE_WEBHOOK_SECRET_CREDENTIAL_ID}" ||
    die "Jenkins SonarQube configuration validation failed"

log_success "SonarQube server configuration verified"
log_success "SonarQube scanner name verified"
log_success "SonarQube scanner version verified"
log_success "SonarQube analysis credential verified"
log_success "SonarQube webhook secret credential verified"

# ---------------------------------------------
# Verify SonarQube Webhook Configuration
# ---------------------------------------------

log_info "Checking SonarQube webhook configuration"

WEBHOOK_RESPONSE="$(sonarqube_api \
    "api/webhooks/list")" ||
    die "Unable to retrieve SonarQube webhooks"

printf '%s' "${WEBHOOK_RESPONSE}" |
    python3 -c '
import json
import sys

data = json.load(sys.stdin)

name = sys.argv[1]
expected_url = sys.argv[2]

webhooks = [
    webhook for webhook in data.get("webhooks", [])
    if webhook.get("name") == name
]

if len(webhooks) != 1:
    sys.exit("Expected exactly one matching webhook")

webhook = webhooks[0]

if webhook.get("url") != expected_url:
    sys.exit("Webhook URL mismatch")

if webhook.get("hasSecret") is not True:
    sys.exit("Webhook secret is not configured")

delivery = webhook.get("latestDelivery")

if delivery:
    print("Latest delivery success:", delivery.get("success"))
    print("Latest HTTP status:", delivery.get("httpStatus"))
else:
    print("No webhook delivery history available")

' "${SONARQUBE_WEBHOOK_NAME}" \
  "${EXPECTED_WEBHOOK_URL}" ||
    die "SonarQube webhook validation failed"

log_success "SonarQube webhook configuration verified"

# ---------------------------------------------
# Final Integration Summary
# ---------------------------------------------

log_separator
log_success "Jenkins-SonarQube integration verified"
log_separator

log_info "Execution Mode: ${MODE}"
log_info "AWS Account: ${TARGET_AWS_ACCOUNT_ID}"
log_info "AWS Region: ${AWS_REGION}"
log_info "Jenkins URL: ${JENKINS_URL}"
log_info "SonarQube URL: ${SONARQUBE_PRIVATE_URL}"
log_info "Plugin Version: ${PLUGIN_VERSION}"
log_info "Server Name: ${SONARQUBE_SERVER_NAME}"
log_info "Scanner Name: ${SONARQUBE_SCANNER_NAME}"
log_info "Scanner Version: ${SONARQUBE_SCANNER_VERSION}"
log_info "Webhook Name: ${SONARQUBE_WEBHOOK_NAME}"
log_info "Webhook URL: ${EXPECTED_WEBHOOK_URL}"
log_info "Log File: ${LOG_FILE}"

log_success "No configuration changes were performed"

log_separator