#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# TERRAFORM BACKEND BOOTSTRAP
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

init_common "11-bootstrap"

require_commands aws

validate_aws_account

# ============================================================
# AWS CLI HELPER
# ============================================================

aws_cli() {
    aws --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}" "$@"
}

# ============================================================
# CREATE S3 BUCKET
# ============================================================

log_info "Checking S3 bucket: ${TF_STATE_BUCKET}"

if BUCKET_CHECK="$(aws_cli s3api head-bucket \
    --bucket "${TF_STATE_BUCKET}" \
    --expected-bucket-owner "${TARGET_AWS_ACCOUNT_ID}" 2>&1)"; then

    log_info "S3 bucket already exists"

elif [[ "${BUCKET_CHECK}" == *"404"* ]]; then

    log_info "Creating Terraform state bucket"

    if [[ "${AWS_REGION}" == "us-east-1" ]]; then

        aws_cli s3api create-bucket \
            --bucket "${TF_STATE_BUCKET}"

    else

        aws_cli s3api create-bucket \
            --bucket "${TF_STATE_BUCKET}" \
            --create-bucket-configuration \
            "LocationConstraint=${AWS_REGION}"

    fi

else

    die "Unable to access S3 bucket: ${BUCKET_CHECK}"

fi

aws_cli s3api wait bucket-exists \
    --bucket "${TF_STATE_BUCKET}" \
    --expected-bucket-owner "${TARGET_AWS_ACCOUNT_ID}"

# Verify bucket region

BUCKET_REGION="$(aws_cli s3api get-bucket-location \
    --bucket "${TF_STATE_BUCKET}" \
    --expected-bucket-owner "${TARGET_AWS_ACCOUNT_ID}" \
    --query LocationConstraint \
    --output text)"

[[ "${BUCKET_REGION}" == "None" ]] && BUCKET_REGION="us-east-1"

[[ "${BUCKET_REGION}" == "${AWS_REGION}" ]] \
    || die "S3 bucket region mismatch"

# ============================================================
# CONFIGURE S3 SECURITY
# ============================================================

log_info "Blocking S3 public access"

aws_cli s3api put-public-access-block \
    --bucket "${TF_STATE_BUCKET}" \
    --expected-bucket-owner "${TARGET_AWS_ACCOUNT_ID}" \
    --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

log_info "Enabling S3 versioning"

aws_cli s3api put-bucket-versioning \
    --bucket "${TF_STATE_BUCKET}" \
    --expected-bucket-owner "${TARGET_AWS_ACCOUNT_ID}" \
    --versioning-configuration Status=Enabled

log_info "Enabling S3 encryption"

aws_cli s3api put-bucket-encryption \
    --bucket "${TF_STATE_BUCKET}" \
    --expected-bucket-owner "${TARGET_AWS_ACCOUNT_ID}" \
    --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'

log_success "Terraform state bucket ready"

# ============================================================
# CREATE DYNAMODB LOCK TABLE
# ============================================================

log_info "Checking DynamoDB table: ${TF_LOCK_TABLE}"

if TABLE_CHECK="$(aws_cli dynamodb describe-table \
    --table-name "${TF_LOCK_TABLE}" 2>&1)"; then

    log_info "DynamoDB table already exists"

elif [[ "${TABLE_CHECK}" == *"ResourceNotFoundException"* ]]; then

    log_info "Creating DynamoDB lock table"

    aws_cli dynamodb create-table \
        --table-name "${TF_LOCK_TABLE}" \
        --attribute-definitions \
            AttributeName=LockID,AttributeType=S \
        --key-schema \
            AttributeName=LockID,KeyType=HASH \
        --billing-mode PAY_PER_REQUEST

else

    die "Unable to access DynamoDB table: ${TABLE_CHECK}"

fi

aws_cli dynamodb wait table-exists \
    --table-name "${TF_LOCK_TABLE}"

KEY_SCHEMA="$(aws_cli dynamodb describe-table \
    --table-name "${TF_LOCK_TABLE}" \
    --query 'Table.KeySchema' \
    --output text)"

KEY_TYPE="$(aws_cli dynamodb describe-table \
    --table-name "${TF_LOCK_TABLE}" \
    --query 'Table.AttributeDefinitions[?AttributeName==`LockID`].AttributeType | [0]' \
    --output text)"

[[ "${KEY_SCHEMA}" == $'LockID\tHASH' && "${KEY_TYPE}" == "S" ]] \
    || die "Invalid DynamoDB lock table schema"

log_success "DynamoDB lock table ready"

# ============================================================
# SUMMARY
# ============================================================

log_separator

log_success "Terraform backend bootstrap completed"

log_info "AWS Account : ${TARGET_AWS_ACCOUNT_ID}"
log_info "AWS Region  : ${AWS_REGION}"
log_info "S3 Bucket   : ${TF_STATE_BUCKET}"
log_info "Lock Table  : ${TF_LOCK_TABLE}"

log_separator