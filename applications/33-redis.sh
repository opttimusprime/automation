
#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# TRIGGER REDIS JENKINS CI PIPELINE
# ============================================================

source "${HOME}/.roboshop/jenkins.env"

JOB_NAME="rs-redis-ci"

echo "Triggering Jenkins job: ${JOB_NAME}"

curl --fail --silent --show-error \
    --connect-timeout 10 \
    --user "${JENKINS_USER}:${JENKINS_API_TOKEN}" \
    --request POST \
    "${JENKINS_URL}/job/${JOB_NAME}/build"

echo "Redis CI build request submitted successfully"
