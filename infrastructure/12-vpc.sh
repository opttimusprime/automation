
#!/usr/bin/env bash

set -Eeuo pipefail

# Load environment configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../config/01-dev.env"

export AWS_REGION
export AWS_DEFAULT_REGION="$AWS_REGION"
export AWS_PAGER=""
export TF_IN_AUTOMATION=true

# Logging configuration
mkdir -p "$LOG_DIR"
LOG_FILE="${LOG_DIR}/vpc-$(date +%Y%m%d-%H%M%S).log"

exec > >(tee -a "$LOG_FILE") 2>&1

trap 'echo "[ERROR] VPC automation failed at line $LINENO"' ERR

echo "=========================================="
echo " RoboShop VPC Automation"
echo "=========================================="
echo "Project     : $PROJECT_NAME"
echo "Environment : $ENVIRONMENT"
echo "Region      : $AWS_REGION"
echo "Started at  : $(date)"
echo "=========================================="

# Step 1: Verify prerequisites
echo "[INFO] Checking prerequisites..."

for cmd in terraform aws; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "[ERROR] $cmd is not installed"
        exit 1
    fi
done

# Step 2: Verify AWS authentication
echo "[INFO] Verifying AWS authentication..."

AWS_ACCOUNT_ID=$(aws sts get-caller-identity \
    --query Account \
    --output text | tr -d '\r')

echo "AWS Account : $AWS_ACCOUNT_ID"
echo "S3 Bucket   : $TF_STATE_BUCKET"
echo "Lock Table  : $TF_LOCK_TABLE"

# Step 3: Verify Terraform directory
echo "[INFO] Checking VPC directory..."

if [[ ! -d "$VPC_DIR" ]]; then
    echo "[ERROR] VPC directory does not exist"
    exit 1
fi

cd "$VPC_DIR"

if [[ ! -f backend.hcl ]]; then
    echo "[ERROR] backend.hcl not found"
    exit 1
fi

# Step 4: Verify Terraform backend
echo "[INFO] Checking S3 backend..."

aws s3api head-bucket \
    --bucket "$TF_STATE_BUCKET" \
    --expected-bucket-owner "$AWS_ACCOUNT_ID" \
    --region "$AWS_REGION"

echo "[INFO] Checking DynamoDB lock table..."

TABLE_STATUS=$(aws dynamodb describe-table \
    --table-name "$TF_LOCK_TABLE" \
    --region "$AWS_REGION" \
    --query 'Table.TableStatus' \
    --output text | tr -d '\r')

if [[ "$TABLE_STATUS" != "ACTIVE" ]]; then
    echo "[ERROR] DynamoDB table is not active"
    exit 1
fi

# Step 5: Initialize Terraform
echo "[INFO] Initializing Terraform..."

terraform init \
    -reconfigure \
    -backend-config=backend.hcl \
    -backend-config="bucket=${TF_STATE_BUCKET}" \
    -backend-config="dynamodb_table=${TF_LOCK_TABLE}" \
    -backend-config="region=${AWS_REGION}" \
    -backend-config="allowed_account_ids=[\"${AWS_ACCOUNT_ID}\"]" \
    -input=false

# Step 6: Validate Terraform
echo "[INFO] Validating Terraform configuration..."

terraform validate

# Step 7: Generate Terraform plan
echo "[INFO] Generating VPC execution plan..."

PLAN_FILE="vpc-automation.tfplan"

# Remove temporary plan when script exits
trap 'rm -f "$PLAN_FILE"' EXIT

terraform plan \
    -input=false \
    -lock-timeout=60s \
    -out="$PLAN_FILE"

echo "[SUCCESS] Terraform planning completed"

# Step 8: Apply Terraform plan
echo "[INFO] Provisioning VPC infrastructure..."

terraform apply \
    -input=false \
    -lock-timeout=60s \
    "$PLAN_FILE"

# Step 9: Display Terraform outputs
echo "[INFO] Displaying Terraform outputs..."

terraform output

echo "=========================================="
echo "[SUCCESS] VPC automation completed"
echo "AWS Account : $AWS_ACCOUNT_ID"
echo "Environment : $ENVIRONMENT"
echo "Region      : $AWS_REGION"
echo "Completed   : $(date)"
echo "Log file    : $LOG_FILE"
echo "=========================================="
