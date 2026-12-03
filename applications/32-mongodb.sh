
#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# TRIGGER MONGODB JENKINS CI PIPELINE
# ============================================================

source "${HOME}/.roboshop/jenkins.env"

JOB_NAME="rs-mongodb-ci"

echo "Triggering Jenkins job: ${JOB_NAME}"

curl --fail --silent --show-error \
    --connect-timeout 10 \
    --user "${JENKINS_USER}:${JENKINS_API_TOKEN}" \
    --request POST \
    "${JENKINS_URL}/job/${JOB_NAME}/build"

echo "MongoDB CI build request submitted successfully"
