#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# SONARQUBE BACKUP AUTOMATION
# ============================================================

SONAR_CONTAINER="sonarqube"
POSTGRES_CONTAINER="sonarqube-postgres"

POSTGRES_USER="sonar"
POSTGRES_DB="sonarqube"

EXTENSIONS_VOLUME="sonarqube_extensions"

BACKUP_DIR="${1:-${HOME}/roboshop-backup/sonarqube}"

TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

BACKUP_NAME="sonarqube-backup-${TIMESTAMP}"
BACKUP_FILE="${BACKUP_DIR}/${BACKUP_NAME}.tar.gz"

umask 077

mkdir -p "${BACKUP_DIR}"

WORK_DIR="$(mktemp -d)"

SONAR_STOPPED=false

# ---------------------------------------------
# Cleanup and Restart
# ---------------------------------------------

cleanup() {

    if [[ "${SONAR_STOPPED}" == "true" ]]; then
        echo "Restarting SonarQube container"
        sudo docker start "${SONAR_CONTAINER}" || true
    fi

    rm -rf "${WORK_DIR}"
}

trap cleanup EXIT

# ---------------------------------------------
# Validate Containers
# ---------------------------------------------

echo "Validating SonarQube containers"

for container in "${SONAR_CONTAINER}" "${POSTGRES_CONTAINER}"; do

    [[ "$(sudo docker inspect \
        --format '{{.State.Running}}' \
        "${container}")" == "true" ]] || {
        echo "ERROR: ${container} is not running"
        exit 1
    }

done

sudo docker volume inspect \
    "${EXTENSIONS_VOLUME}" >/dev/null

# ---------------------------------------------
# Capture Version Information
# ---------------------------------------------

echo "Capturing version information"

{
    echo "Backup timestamp: ${TIMESTAMP}"

    echo "SonarQube version:"
    curl -fsS http://localhost:9000/api/server/version
    echo

    echo "SonarQube image:"
    sudo docker inspect \
        --format '{{.Config.Image}} {{.Image}}' \
        "${SONAR_CONTAINER}"

    echo "PostgreSQL image:"
    sudo docker inspect \
        --format '{{.Config.Image}} {{.Image}}' \
        "${POSTGRES_CONTAINER}"

    echo "SonarQube image digest:"
    sudo docker image inspect \
        "$(sudo docker inspect --format '{{.Image}}' \
        "${SONAR_CONTAINER}")" \
        --format '{{json .RepoDigests}}'

    echo "PostgreSQL version:"
    sudo docker exec "${POSTGRES_CONTAINER}" \
        postgres --version

} > "${WORK_DIR}/versions.txt"

# ---------------------------------------------
# Stop SonarQube
# ---------------------------------------------

echo "Stopping SonarQube container"

sudo docker stop "${SONAR_CONTAINER}"

SONAR_STOPPED=true

# ---------------------------------------------
# Backup PostgreSQL Database
# ---------------------------------------------

echo "Creating PostgreSQL database backup"

sudo docker exec "${POSTGRES_CONTAINER}" \
    pg_dump \
    -U "${POSTGRES_USER}" \
    -d "${POSTGRES_DB}" \
    --format=custom \
    > "${WORK_DIR}/sonarqube-db.dump"

echo "Validating PostgreSQL backup"

sudo docker exec -i "${POSTGRES_CONTAINER}" \
    pg_restore --list \
    < "${WORK_DIR}/sonarqube-db.dump" \
    > /dev/null

# ---------------------------------------------
# Backup SonarQube Extensions
# ---------------------------------------------

echo "Creating SonarQube extensions backup"

EXTENSIONS_PATH="$(sudo docker volume inspect \
    --format '{{.Mountpoint}}' \
    "${EXTENSIONS_VOLUME}")"

sudo tar -czf - \
    -C "${EXTENSIONS_PATH}" . \
    > "${WORK_DIR}/sonarqube-extensions.tar.gz"

gzip -t "${WORK_DIR}/sonarqube-extensions.tar.gz"

# ---------------------------------------------
# Create Final Backup Archive
# ---------------------------------------------

echo "Creating final backup archive"

tar -czf "${BACKUP_FILE}" \
    -C "${WORK_DIR}" .

echo "Validating backup archive"

gzip -t "${BACKUP_FILE}"

# ---------------------------------------------
# Generate SHA-256 Checksum
# ---------------------------------------------

echo "Generating SHA-256 checksum"

(
    cd "${BACKUP_DIR}"

    sha256sum "$(basename "${BACKUP_FILE}")" \
        > "$(basename "${BACKUP_FILE}").sha256"

    sha256sum -c "$(basename "${BACKUP_FILE}").sha256"
)

# ---------------------------------------------
# Restart SonarQube
# ---------------------------------------------

echo "Restarting SonarQube container"

sudo docker start "${SONAR_CONTAINER}"

SONAR_STOPPED=false

# ---------------------------------------------
# Validate SonarQube Health
# ---------------------------------------------

echo "Waiting for SonarQube to become ready"

SONAR_READY=false

for attempt in $(seq 1 90); do

    if curl -fsS --max-time 5 \
        http://localhost:9000/api/system/status \
        | grep -Eq '"status"[[:space:]]*:[[:space:]]*"UP"'; then

        SONAR_READY=true
        break

    fi

    echo "Readiness attempt: ${attempt}"
    sleep 10

done

if [[ "${SONAR_READY}" != "true" ]]; then
    echo "ERROR: Backup created, but SonarQube is not ready"
    exit 1
fi

# ---------------------------------------------
# Backup Summary
# ---------------------------------------------

echo "============================================="
echo "SonarQube backup completed successfully"
echo "Backup file: ${BACKUP_FILE}"
echo "Checksum: ${BACKUP_FILE}.sha256"
echo "SonarQube status: UP"
echo "============================================="

du -h "${BACKUP_FILE}"
