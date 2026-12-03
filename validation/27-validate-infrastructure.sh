#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# AWS INFRASTRUCTURE VALIDATION
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

init_common "27-validate-infrastructure"

require_commands aws

validate_aws_account

aws_cli() {
    aws --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}" "$@"
}

log_info "Checking Terraform state bucket"

aws_cli s3api head-bucket \
    --bucket "${TF_STATE_BUCKET}" \
    --expected-bucket-owner "${TARGET_AWS_ACCOUNT_ID}"

log_info "Checking DynamoDB lock table"

TABLE_STATUS="$(aws_cli dynamodb describe-table \
    --table-name "${TF_LOCK_TABLE}" \
    --query 'Table.TableStatus' \
    --output text)"

[[ "${TABLE_STATUS}" == "ACTIVE" ]] \
    || die "DynamoDB lock table is not active"

log_info "Checking VPCs"

aws_cli ec2 describe-vpcs \
    --query 'Vpcs[].{ID:VpcId,CIDR:CidrBlock,State:State}' \
    --output table

log_info "Checking subnets"

aws_cli ec2 describe-subnets \
    --query 'Subnets[].{ID:SubnetId,VPC:VpcId,AZ:AvailabilityZone}' \
    --output table

log_info "Checking NAT gateways"

aws_cli ec2 describe-nat-gateways \
    --query 'NatGateways[].{ID:NatGatewayId,State:State}' \
    --output table

log_info "Checking EC2 instances"

aws_cli ec2 describe-instances \
    --query 'Reservations[].Instances[].{ID:InstanceId,Type:InstanceType,State:State.Name,IP:PrivateIpAddress}' \
    --output table

log_info "Checking EKS clusters"

aws_cli eks list-clusters \
    --output table

log_info "Checking ACM certificates"

aws_cli acm list-certificates \
    --output table

log_info "Checking ECR repositories"

aws_cli ecr describe-repositories \
    --query 'repositories[].repositoryName' \
    --output table

log_info "Checking Secrets Manager"

aws_cli secretsmanager list-secrets \
    --filters "Key=name,Values=${PROJECT_NAME}/${ENVIRONMENT}/" \
    --query 'SecretList[].Name' \
    --output table

log_separator

log_success "AWS infrastructure inventory completed"

log_separator