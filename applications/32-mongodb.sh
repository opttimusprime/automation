
#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# MONGODB DEPLOYMENT THROUGH GITHUB AND JENKINS CI/CD
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

COMPONENT="mongodb"

REPO_DIR="${WORKSPACE_ROOT}/${COMPONENT}"

SOURCE_BRANCH="feature-01"

TARGET_BRANCH="develop"

TIMESTAMP="$(date '+%Y-%m-%d %H:%M:%S %Z')"

COMMIT_MESSAGE="Trigger MongoDB DEV deployment - ${TIMESTAMP}"

# ============================================================
# CHECK REQUIRED COMMANDS
# ============================================================

command -v git >/dev/null
command -v gh >/dev/null

gh auth status

# ============================================================
# PREPARE MONGODB REPOSITORY
# ============================================================

cd "${REPO_DIR}"

if [[ -n "$(git status --porcelain)" ]]; then
    echo "ERROR: Repository contains uncommitted changes"
    exit 1
fi

git switch "${SOURCE_BRANCH}"

git pull --ff-only origin "${SOURCE_BRANCH}"

# ============================================================
# UPDATE README
# ============================================================

echo "Updating README.md"

printf '\n- DEV deployment requested: %s\n' \
    "${TIMESTAMP}" >> README.md

# ============================================================
# COMMIT AND PUSH
# ============================================================

git add README.md

git commit -m "${COMMIT_MESSAGE}"

git push origin "${SOURCE_BRANCH}"

# ============================================================
# CREATE PULL REQUEST
# ============================================================

gh pr create \
    --base "${TARGET_BRANCH}" \
    --head "${SOURCE_BRANCH}" \
    --title "${COMMIT_MESSAGE}" \
    --body "Trigger MongoDB deployment to DEV EKS through Jenkins CI/CD."

# ============================================================
# COMPLETION
# ============================================================

echo "============================================="
echo "MongoDB README updated successfully"
echo "Changes committed and pushed"
echo "Pull request created successfully"
echo "Source branch: ${SOURCE_BRANCH}"
echo "Target branch: ${TARGET_BRANCH}"
echo "Merge the PR to initiate Jenkins CI/CD"
echo "============================================="
