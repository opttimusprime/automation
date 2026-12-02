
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
LOG_FILE="${LOG_DIR}/02-k8s-workstation-$(date +%Y%m%d-%H%M%S).log"

exec > >(tee -a "$LOG_FILE") 2>&1

trap 'echo "[ERROR] Workstation automation failed at line $LINENO"' ERR

echo "=========================================="
echo " RoboShop K8s Workstation Automation"
echo "=========================================="
echo "Project     : $PROJECT_NAME"
echo "Environment : $ENVIRONMENT"
echo "Region      : $AWS_REGION"
echo "Started at  : $(date)"
echo "=========================================="

# Step 1: Verify prerequisites
echo "[INFO] Checking prerequisites..."

for cmd in aws terraform ssh-keygen; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "[ERROR] $cmd is not installed"
        exit 1
    fi
done

# Step 2: Verify AWS authentication
echo "[INFO] Verifying AWS authentication..."

AWS_ACCOUNT_ID=$(aws sts get-caller-identity \
    --query Account \
    --output text \
    --region "$AWS_REGION" | tr -d '\r')

echo "AWS Account : $AWS_ACCOUNT_ID"
echo "S3 Bucket   : $TF_STATE_BUCKET"
echo "Lock Table  : $TF_LOCK_TABLE"
echo "Key Pair    : $BASTION_KEY_NAME"

# Step 3: Verify Terraform directory
echo "[INFO] Checking workstation directory..."

if [[ ! -d "$WORKSTATION_DIR" ]]; then
    echo "[ERROR] Workstation directory does not exist"
    exit 1
fi

cd "$WORKSTATION_DIR"

if [[ ! -f backend.hcl ]]; then
    echo "[ERROR] backend.hcl not found"
    exit 1
fi

# Step 4: Verify S3 backend
echo "[INFO] Checking S3 backend..."

aws s3api head-bucket \
    --bucket "$TF_STATE_BUCKET" \
    --expected-bucket-owner "$AWS_ACCOUNT_ID" \
    --region "$AWS_REGION"

# Step 5: Verify DynamoDB lock table
echo "[INFO] Checking DynamoDB lock table..."

TABLE_STATUS=$(aws dynamodb describe-table \
    --table-name "$TF_LOCK_TABLE" \
    --region "$AWS_REGION" \
    --query 'Table.TableStatus' \
    --output text | tr -d '\r')

if [[ "$TABLE_STATUS" != "ACTIVE" ]]; then
    echo "[ERROR] DynamoDB table is not ACTIVE"
    exit 1
fi

# Step 6: Verify VPC remote state
echo "[INFO] Checking VPC remote state..."

aws s3api head-object \
    --bucket "$TF_STATE_BUCKET" \
    --key "${PROJECT_NAME}/${ENVIRONMENT}/bootstrap/vpc/terraform.tfstate" \
    --expected-bucket-owner "$AWS_ACCOUNT_ID" \
    --region "$AWS_REGION" >/dev/null

echo "[SUCCESS] VPC remote state available"

# Step 7: Verify Bastion EC2 key pair
echo "[INFO] Checking Bastion EC2 key pair..."

KEY_NAME="$BASTION_KEY_NAME"

if [[ ! -s "$BASTION_PUBLIC_KEY" ]]; then
    echo "[ERROR] Bastion public key not found or empty"
    echo "[ERROR] Expected file: $BASTION_PUBLIC_KEY"
    exit 1
fi

# Retrieve local public key fingerprint
LOCAL_FINGERPRINT=$(ssh-keygen -E sha256 \
    -lf "$BASTION_PUBLIC_KEY" \
    | awk '{print $2}' \
    | sed 's/^SHA256://; s/=*$//' \
    | tr -d '\r')

# Retrieve AWS key pair fingerprint
AWS_FINGERPRINT=$(aws ec2 describe-key-pairs \
    --key-names "$KEY_NAME" \
    --region "$AWS_REGION" \
    --query 'KeyPairs[0].KeyFingerprint' \
    --output text \
    | tr -d '\r' \
    | sed 's/^SHA256://; s/=*$//')

# Verify fingerprints
if [[ -z "$LOCAL_FINGERPRINT" || \
      "$LOCAL_FINGERPRINT" != "$AWS_FINGERPRINT" ]]; then

    echo "[ERROR] EC2 key pair fingerprint mismatch"
    echo "Key pair          : $KEY_NAME"
    echo "Local fingerprint : $LOCAL_FINGERPRINT"
    echo "AWS fingerprint   : $AWS_FINGERPRINT"

    exit 1
fi

echo "[SUCCESS] Bastion EC2 key pair verified"

# Step 8: Initialize Terraform
echo "[INFO] Initializing Terraform..."

terraform init \
    -reconfigure \
    -backend-config=backend.hcl \
    -backend-config="bucket=${TF_STATE_BUCKET}" \
    -backend-config="dynamodb_table=${TF_LOCK_TABLE}" \
    -backend-config="region=${AWS_REGION}" \
    -backend-config="allowed_account_ids=[\"${AWS_ACCOUNT_ID}\"]" \
    -input=false

# Step 9: Check Terraform formatting
echo "[INFO] Checking Terraform formatting..."

terraform fmt -check -recursive

# Step 10: Validate Terraform
echo "[INFO] Validating Terraform configuration..."

terraform validate

# Step 11: Generate Terraform plan
echo "[INFO] Generating workstation execution plan..."

PLAN_FILE="workstation-automation.tfplan"

# Remove temporary plan when script exits
trap 'rm -f "$PLAN_FILE"' EXIT

terraform plan \
    -input=false \
    -lock-timeout=60s \
    -var="key_name=${BASTION_KEY_NAME}" \
    -out="$PLAN_FILE"

echo "[SUCCESS] Terraform planning completed"

# Step 12: Apply Terraform plan
echo "[INFO] Provisioning K8s workstation..."

terraform apply \
    -input=false \
    -lock-timeout=60s \
    "$PLAN_FILE"

# Step 13: Display Terraform outputs
echo "[INFO] Displaying workstation Terraform outputs..."

terraform output

echo "=========================================="
echo "[SUCCESS] Workstation infrastructure applied"
echo "AWS Account : $AWS_ACCOUNT_ID"
echo "Environment : $ENVIRONMENT"
echo "Region      : $AWS_REGION"
echo "Key Pair    : $BASTION_KEY_NAME"
echo "Completed   : $(date)"
echo "Log file    : $LOG_FILE"
echo "=========================================="
