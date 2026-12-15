#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# SONARQUBE RESTORE AUTOMATION
# ============================================================

SONAR_CONTAINER="sonarqube"
POSTGRES_CONTAINER="sonarqube-postgres"

POSTGRES_USER="sonar"
POSTGRES_DB="sonarqube"

EXTENSIONS_VOLUME="sonarqube_extensions"
DATA_VOLUME="sonarqube_data"

BACKUP_FILE="${1:?Provide SonarQube backup archive path}"

TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

PRESERVE_DIR="${HOME}/roboshop-backup/sonarqube/before-restore-${TIMESTAMP}"

umask 077

# ---------------------------------------------
# Utility Functions
# ---------------------------------------------

die() {
    echo "ERROR: $*" >&2
    exit 1
}

for cmd in sudo docker curl tar gzip sha256sum awk grep find; do
    command -v "${cmd}" >/dev/null 2>&1 \
        || die "Required command not found: ${cmd}"
done

WORK_DIR="$(mktemp -d)"

RESTORE_STARTED=false
RESTORE_COMPLETED=false

cleanup() {

    local rc=$?

    if [[ "${RESTORE_STARTED}" == "true" &&
          "${RESTORE_COMPLETED}" != "true" ]]; then

        sudo docker stop "${SONAR_CONTAINER}" \
            >/dev/null 2>&1 || true

        echo "WARNING: Restoration did not complete"
        echo "SonarQube has been left stopped"
        echo "Recovery directory: ${PRESERVE_DIR}"
        echo "Do not restart until the database is verified"

    fi

    rm -rf "${WORK_DIR}"

    return "${rc}"
}

trap cleanup EXIT

# ---------------------------------------------
# Validate Backup Files
# ---------------------------------------------

echo "Validating backup files"

[[ -f "${BACKUP_FILE}" ]] \
    || die "Backup archive not found"

[[ -f "${BACKUP_FILE}.sha256" ]] \
    || die "Backup checksum file not found"

EXPECTED_CHECKSUM="$(awk 'NR==1 {print $1}' \
    "${BACKUP_FILE}.sha256")"

ACTUAL_CHECKSUM="$(sha256sum "${BACKUP_FILE}" \
    | awk '{print $1}')"

[[ "${EXPECTED_CHECKSUM}" == "${ACTUAL_CHECKSUM}" ]] \
    || die "Backup checksum validation failed"

echo "SHA-256 checksum validation passed"

gzip -t "${BACKUP_FILE}"

# ---------------------------------------------
# Validate Backup Archive Structure
# ---------------------------------------------

echo "Checking backup archive structure"

tar -tzf "${BACKUP_FILE}"

EXPECTED_FILES="$(printf '%s\n' \
    './' \
    './versions.txt' \
    './sonarqube-db.dump' \
    './sonarqube-extensions.tar.gz' | sort)"

ACTUAL_FILES="$(tar -tzf "${BACKUP_FILE}" | sort)"

[[ "${EXPECTED_FILES}" == "${ACTUAL_FILES}" ]] \
    || die "Unexpected backup archive structure"

# Extract only the expected backup files

for file in versions.txt \
    sonarqube-db.dump \
    sonarqube-extensions.tar.gz; do

    tar -xOzf "${BACKUP_FILE}" "./${file}" \
        > "${WORK_DIR}/${file}"

    [[ -s "${WORK_DIR}/${file}" ]] \
        || die "Backup file is empty: ${file}"

done

gzip -t "${WORK_DIR}/sonarqube-extensions.tar.gz"

echo "Backup archive validation passed"

# ---------------------------------------------
# Validate Docker Containers
# ---------------------------------------------

echo "Validating Docker containers"

for container in "${SONAR_CONTAINER}" \
    "${POSTGRES_CONTAINER}"; do

    sudo docker container inspect \
        "${container}" >/dev/null \
        || die "Container not found: ${container}"

done

[[ "$(sudo docker inspect \
    --format '{{.State.Running}}' \
    "${POSTGRES_CONTAINER}")" == "true" ]] \
    || die "PostgreSQL container is not running"

# ---------------------------------------------
# Validate Docker Volumes
# ---------------------------------------------

EXTENSIONS_PATH="$(sudo docker volume inspect \
    --format '{{.Mountpoint}}' \
    "${EXTENSIONS_VOLUME}")"

DATA_PATH="$(sudo docker volume inspect \
    --format '{{.Mountpoint}}' \
    "${DATA_VOLUME}")"

[[ -n "${EXTENSIONS_PATH}" &&
   "${EXTENSIONS_PATH}" != "/" ]] \
    || die "Invalid extensions volume path"

[[ -n "${DATA_PATH}" &&
   "${DATA_PATH}" != "/" ]] \
    || die "Invalid data volume path"

sudo test -d "${EXTENSIONS_PATH}" \
    || die "Extensions directory not found"

sudo test -d "${DATA_PATH}" \
    || die "Data directory not found"

[[ "$(sudo docker inspect --format \
    '{{range .Mounts}}{{if eq .Destination "/opt/sonarqube/extensions"}}{{.Name}}{{end}}{{end}}' \
    "${SONAR_CONTAINER}")" == "${EXTENSIONS_VOLUME}" ]] \
    || die "Extensions volume mount mismatch"

[[ "$(sudo docker inspect --format \
    '{{range .Mounts}}{{if eq .Destination "/opt/sonarqube/data"}}{{.Name}}{{end}}{{end}}' \
    "${SONAR_CONTAINER}")" == "${DATA_VOLUME}" ]] \
    || die "Data volume mount mismatch"

# ---------------------------------------------
# Validate Version Compatibility
# ---------------------------------------------

echo "Backup version information"

cat "${WORK_DIR}/versions.txt"

BACKUP_SONAR_VERSION="$(awk \
    '/^SonarQube version:$/ {getline; print; exit}' \
    "${WORK_DIR}/versions.txt")"

BACKUP_SONAR_IMAGE_ID="$(awk \
    '/^SonarQube image:$/ {getline; print $2; exit}' \
    "${WORK_DIR}/versions.txt")"

BACKUP_POSTGRES_VERSION="$(awk \
    '/^PostgreSQL version:$/ {getline; print; exit}' \
    "${WORK_DIR}/versions.txt")"

CURRENT_SONAR_IMAGE_ID="$(sudo docker inspect \
    --format '{{.Image}}' \
    "${SONAR_CONTAINER}")"

CURRENT_POSTGRES_VERSION="$(sudo docker exec \
    "${POSTGRES_CONTAINER}" postgres --version)"

[[ -n "${BACKUP_SONAR_VERSION}" &&
   -n "${BACKUP_SONAR_IMAGE_ID}" &&
   -n "${BACKUP_POSTGRES_VERSION}" ]] \
    || die "Backup version metadata is incomplete"

echo "Backup SonarQube version: ${BACKUP_SONAR_VERSION}"
echo "Backup image ID: ${BACKUP_SONAR_IMAGE_ID}"
echo "Current image ID: ${CURRENT_SONAR_IMAGE_ID}"

[[ "${BACKUP_SONAR_IMAGE_ID}" == \
   "${CURRENT_SONAR_IMAGE_ID}" ]] \
    || die "SonarQube image version mismatch"

echo "Backup PostgreSQL: ${BACKUP_POSTGRES_VERSION}"
echo "Current PostgreSQL: ${CURRENT_POSTGRES_VERSION}"

[[ "${BACKUP_POSTGRES_VERSION}" == \
   "${CURRENT_POSTGRES_VERSION}" ]] \
    || die "PostgreSQL version mismatch"

echo "Version compatibility validation passed"

# ---------------------------------------------
# Validate PostgreSQL Backup
# ---------------------------------------------

echo "Validating PostgreSQL database dump"

sudo docker exec -i "${POSTGRES_CONTAINER}" \
    pg_restore --list \
    < "${WORK_DIR}/sonarqube-db.dump" \
    > /dev/null

echo "PostgreSQL dump validation passed"

# ---------------------------------------------
# Validate PostgreSQL Readiness
# ---------------------------------------------

sudo docker exec "${POSTGRES_CONTAINER}" \
    pg_isready \
    -U "${POSTGRES_USER}" \
    -d "${POSTGRES_DB}" \
    -h 127.0.0.1 \
    || die "PostgreSQL is not ready"

# ---------------------------------------------
# Restore Confirmation
# ---------------------------------------------

echo "============================================="
echo "SonarQube Restoration Summary"
echo "============================================="
echo "Backup archive: ${BACKUP_FILE}"
echo "Database: ${POSTGRES_DB}"
echo "SonarQube container: ${SONAR_CONTAINER}"
echo "PostgreSQL container: ${POSTGRES_CONTAINER}"
echo "Recovery directory: ${PRESERVE_DIR}"
echo "============================================="

echo "WARNING: Existing SonarQube data will be replaced"
echo "Use only trusted backup archives"

read -r -p "Type RESTORE to continue: " confirmation

[[ "${confirmation}" == "RESTORE" ]] \
    || die "Restoration cancelled"

# ---------------------------------------------
# Stop SonarQube Container
# ---------------------------------------------

echo "Stopping SonarQube container"

sudo docker stop "${SONAR_CONTAINER}"

RESTORE_STARTED=true

# ---------------------------------------------
# Preserve Existing Database and Extensions
# ---------------------------------------------

echo "Preserving existing SonarQube data"

mkdir -p "${PRESERVE_DIR}"

sudo docker exec "${POSTGRES_CONTAINER}" \
    pg_dump \
    -U "${POSTGRES_USER}" \
    -d "${POSTGRES_DB}" \
    --format=custom \
    > "${PRESERVE_DIR}/sonarqube-db.dump"

sudo docker exec -i "${POSTGRES_CONTAINER}" \
    pg_restore --list \
    < "${PRESERVE_DIR}/sonarqube-db.dump" \
    > /dev/null

sudo tar -czf - \
    -C "${EXTENSIONS_PATH}" . \
    > "${PRESERVE_DIR}/sonarqube-extensions.tar.gz"

gzip -t "${PRESERVE_DIR}/sonarqube-extensions.tar.gz"

(
    cd "${PRESERVE_DIR}"

    sha256sum \
        sonarqube-db.dump \
        sonarqube-extensions.tar.gz \
        > SHA256SUMS

    sha256sum -c SHA256SUMS
)

echo "Existing data preserved successfully"

# ---------------------------------------------
# Recreate PostgreSQL Database
# ---------------------------------------------

echo "Recreating SonarQube database"

sudo docker exec "${POSTGRES_CONTAINER}" \
    dropdb \
    -U "${POSTGRES_USER}" \
    --if-exists \
    --force \
    "${POSTGRES_DB}"

sudo docker exec "${POSTGRES_CONTAINER}" \
    createdb \
    -U "${POSTGRES_USER}" \
    --owner="${POSTGRES_USER}" \
    "${POSTGRES_DB}"

# ---------------------------------------------
# Restore PostgreSQL Database
# ---------------------------------------------

echo "Restoring PostgreSQL database"

sudo docker exec -i "${POSTGRES_CONTAINER}" \
    pg_restore \
    -U "${POSTGRES_USER}" \
    -d "${POSTGRES_DB}" \
    --no-owner \
    --no-privileges \
    --single-transaction \
    --exit-on-error \
    < "${WORK_DIR}/sonarqube-db.dump"

echo "PostgreSQL database restored successfully"

# ---------------------------------------------
# Restore SonarQube Extensions
# ---------------------------------------------

echo "Restoring SonarQube extensions"

sudo find "${EXTENSIONS_PATH}" \
    -mindepth 1 \
    -maxdepth 1 \
    -exec rm -rf -- {} +

sudo tar -xzpf \
    "${WORK_DIR}/sonarqube-extensions.tar.gz" \
    -C "${EXTENSIONS_PATH}"

echo "SonarQube extensions restored successfully"

# ---------------------------------------------
# Clear Elasticsearch Indexes
# ---------------------------------------------

echo "Removing existing Elasticsearch indexes"

sudo find "${DATA_PATH}" \
    -mindepth 1 \
    -maxdepth 1 \
    -type d \
    -name 'es[0-9]*' \
    -exec rm -rf -- {} +

echo "Elasticsearch indexes will be rebuilt"

# ---------------------------------------------
# Start SonarQube Container
# ---------------------------------------------

echo "Starting SonarQube container"

sudo docker start "${SONAR_CONTAINER}"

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

    sudo docker logs --tail 100 "${SONAR_CONTAINER}"

    die "SonarQube failed to become ready"

fi

# ---------------------------------------------
# Verify Restored SonarQube Version
# ---------------------------------------------

RESTORED_VERSION="$(curl -fsS \
    http://localhost:9000/api/server/version)"

[[ "${RESTORED_VERSION}" == \
   "${BACKUP_SONAR_VERSION}" ]] \
    || die "Restored SonarQube version mismatch"

RESTORE_COMPLETED=true

# ---------------------------------------------
# Restoration Summary
# ---------------------------------------------

echo "============================================="
echo "SonarQube restoration completed successfully"
echo "============================================="
echo "Backup archive: ${BACKUP_FILE}"
echo "SonarQube version: ${RESTORED_VERSION}"
echo "SonarQube status: UP"
echo "Previous data preserved at: ${PRESERVE_DIR}"
echo "Completed at: $(date)"
echo "============================================="

sudo docker ps
