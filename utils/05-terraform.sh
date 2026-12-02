#!/usr/bin/env bash

# ============================================================
# TERRAFORM COMMON UTILITY
# ============================================================

# Initialize Terraform backend
terraform_init() {

    local tf_dir="$1"

    require_commands aws terraform
    require_directory "${tf_dir}"
    require_file "${tf_dir}/backend.hcl"

    validate_aws_account

    log_info "Initializing Terraform: ${tf_dir}"

    terraform -chdir="${tf_dir}" init \
        -reconfigure \
        -input=false \
        -backend-config=backend.hcl \
        -backend-config="bucket=${TF_STATE_BUCKET}" \
        -backend-config="region=${AWS_REGION}" \
        -backend-config="allowed_account_ids=[\"${TARGET_AWS_ACCOUNT_ID}\"]" \
        || die "Terraform initialization failed"

    log_success "Terraform initialization completed"
}


# Validate Terraform configuration
terraform_validate() {

    local tf_dir="$1"

    log_info "Validating Terraform configuration"

    terraform -chdir="${tf_dir}" validate \
        || die "Terraform validation failed"

    log_success "Terraform validation completed"
}


# Generate and apply Terraform plan
terraform_apply() (

    local tf_dir="$1"
    shift

    validate_aws_account

    local plan_dir
    local plan_file

    plan_dir="$(mktemp -d)" \
        || die "Unable to create temporary plan directory"

    trap 'rm -rf -- "${plan_dir}"' EXIT

    plan_file="${plan_dir}/deployment.tfplan"

    log_info "Generating Terraform plan"

    terraform -chdir="${tf_dir}" plan \
        -input=false \
        -lock-timeout="${TF_LOCK_TIMEOUT:-60s}" \
        -out="${plan_file}" \
        "$@" \
        -var="aws_account_id=${TARGET_AWS_ACCOUNT_ID}" \
        || die "Terraform plan failed"

    log_success "Terraform plan completed"

    validate_aws_account

    log_info "Applying Terraform plan"

    terraform -chdir="${tf_dir}" apply \
        -input=false \
        -lock-timeout="${TF_LOCK_TIMEOUT:-60s}" \
        "${plan_file}" \
        || die "Terraform apply failed"

    log_success "Terraform deployment completed"
)


# Complete Terraform deployment
terraform_deploy() {

    local tf_dir="$1"
    shift

    terraform_init "${tf_dir}"
    terraform_validate "${tf_dir}"
    terraform_apply "${tf_dir}" "$@" \
        || die "Terraform deployment failed"
}