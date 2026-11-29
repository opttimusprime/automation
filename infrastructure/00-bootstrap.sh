
#!/usr/bin/env bash

set -Eeuo pipefail

# Load environment configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../config/dev.env"

export AWS_REGION
export AWS_DEFAULT_REGION="$AWS_REGION"
export AWS_PAGER=""

# Logging
mkdir -p "$LOG_DIR"
LOG_FILE="${LOG_DIR}/bootstrap-$(date +%Y%m%d-%H%M%S).log"

exec > >(tee -a "$LOG_FILE") 2>&1

trap 'echo "[ERROR] Bootstrap failed at line $LINENO"' ERR

echo "=========================================="
echo " RoboShop AWS Bootstrap"
echo "=========================================="

# Step 1: Verify AWS CLI
echo "[INFO] Checking AWS CLI..."

if ! command -v aws >/dev/null 2>&1; then
    echo "[ERROR] AWS CLI is not installed"
    exit 1
fi

# Step 2: Retrieve AWS account ID
echo "[INFO] Verifying AWS authentication..."

AWS_ACCOUNT_ID=$(aws sts get-caller-identity \
    --query Account \
    --output text)

echo "AWS Account : $AWS_ACCOUNT_ID"
echo "AWS Region  : $AWS_REGION"
echo "S3 Bucket   : $TF_STATE_BUCKET"
echo "Lock Table  : $TF_LOCK_TABLE"

# Confirm target AWS account
read -r -p "Proceed with this AWS account? (yes/no): " CONFIRM

if [[ "$CONFIRM" != "yes" ]]; then
    echo "[INFO] Bootstrap cancelled"
    exit 1
fi

# Step 3: Create S3 bucket
echo "[INFO] Checking S3 bucket..."

if BUCKET_RESULT=$(aws s3api head-bucket \
    --bucket "$TF_STATE_BUCKET" \
    --expected-bucket-owner "$AWS_ACCOUNT_ID" \
    2>&1); then

    echo "[INFO] S3 bucket already exists"

elif [[ "$BUCKET_RESULT" == *"(404)"* || \
        "$BUCKET_RESULT" == *"(NotFound)"* ]]; then

    echo "[INFO] Creating S3 bucket..."

    if [[ "$AWS_REGION" == "us-east-1" ]]; then

        aws s3api create-bucket \
            --bucket "$TF_STATE_BUCKET" \
            --region "$AWS_REGION"

    else

        aws s3api create-bucket \
            --bucket "$TF_STATE_BUCKET" \
            --region "$AWS_REGION" \
            --create-bucket-configuration \
            "LocationConstraint=$AWS_REGION"

    fi

else
    echo "[ERROR] Unable to access S3 bucket"
    echo "$BUCKET_RESULT"
    exit 1
fi

# Verify bucket ownership
aws s3api head-bucket \
    --bucket "$TF_STATE_BUCKET" \
    --expected-bucket-owner "$AWS_ACCOUNT_ID"

# Verify bucket region
BUCKET_REGION=$(aws s3api get-bucket-location \
    --bucket "$TF_STATE_BUCKET" \
    --expected-bucket-owner "$AWS_ACCOUNT_ID" \
    --query LocationConstraint \
    --output text)

if [[ "$BUCKET_REGION" == "None" ]]; then
    BUCKET_REGION="us-east-1"
fi

if [[ "$BUCKET_REGION" != "$AWS_REGION" ]]; then
    echo "[ERROR] S3 bucket region mismatch"
    exit 1
fi

# Step 4: Block S3 public access
echo "[INFO] Blocking S3 public access..."

aws s3api put-public-access-block \
    --bucket "$TF_STATE_BUCKET" \
    --expected-bucket-owner "$AWS_ACCOUNT_ID" \
    --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

# Step 5: Enable S3 versioning
echo "[INFO] Enabling S3 versioning..."

aws s3api put-bucket-versioning \
    --bucket "$TF_STATE_BUCKET" \
    --expected-bucket-owner "$AWS_ACCOUNT_ID" \
    --versioning-configuration Status=Enabled

# Step 6: Enable S3 encryption
echo "[INFO] Enabling S3 encryption..."

aws s3api put-bucket-encryption \
    --bucket "$TF_STATE_BUCKET" \
    --expected-bucket-owner "$AWS_ACCOUNT_ID" \
    --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'

# Step 7: Create DynamoDB lock table
echo "[INFO] Checking DynamoDB table..."

if TABLE_RESULT=$(aws dynamodb describe-table \
    --table-name "$TF_LOCK_TABLE" \
    --region "$AWS_REGION" \
    2>&1); then

    echo "[INFO] DynamoDB table already exists"

elif [[ "$TABLE_RESULT" == *"ResourceNotFoundException"* ]]; then

    echo "[INFO] Creating DynamoDB table..."

    aws dynamodb create-table \
        --table-name "$TF_LOCK_TABLE" \
        --attribute-definitions \
        AttributeName=LockID,AttributeType=S \
        --key-schema \
        AttributeName=LockID,KeyType=HASH \
        --billing-mode PAY_PER_REQUEST \
        --region "$AWS_REGION"

else
    echo "[ERROR] Unable to access DynamoDB table"
    echo "$TABLE_RESULT"
    exit 1
fi

# Step 8: Wait for DynamoDB table
echo "[INFO] Waiting for DynamoDB table..."

aws dynamodb wait table-exists \
    --table-name "$TF_LOCK_TABLE" \
    --region "$AWS_REGION"

TABLE_STATUS=$(aws dynamodb describe-table \
    --table-name "$TF_LOCK_TABLE" \
    --query 'Table.TableStatus' \
    --output text)

if [[ "$TABLE_STATUS" != "ACTIVE" ]]; then
    echo "[ERROR] DynamoDB table is not active"
    exit 1
fi

# Verify DynamoDB key schema
KEY_SCHEMA=$(aws dynamodb describe-table \
    --table-name "$TF_LOCK_TABLE" \
    --query 'Table.KeySchema[].[AttributeName,KeyType]' \
    --output text)

KEY_TYPE=$(aws dynamodb describe-table \
    --table-name "$TF_LOCK_TABLE" \
    --query "Table.AttributeDefinitions[?AttributeName=='LockID'].AttributeType" \
    --output text)

if [[ "$KEY_SCHEMA" != $'LockID\tHASH' || "$KEY_TYPE" != "S" ]]; then
    echo "[ERROR] Invalid DynamoDB key schema"
    exit 1
fi

echo "=========================================="
echo "[SUCCESS] AWS Bootstrap completed"
echo "AWS Account : $AWS_ACCOUNT_ID"
echo "AWS Region  : $AWS_REGION"
echo "S3 Bucket   : $TF_STATE_BUCKET"
echo "Lock Table  : $TF_LOCK_TABLE"
echo "Completed   : $(date)"
echo "=========================================="
