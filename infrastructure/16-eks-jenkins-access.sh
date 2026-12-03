cat > infrastructure/16-eks-jenkins-access.sh <<'EOF'
#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"

init_common "16-eks-jenkins-access"

validate_aws_account

require_commands aws

: "${EKS_CLUSTER_NAME:?Configure EKS_CLUSTER_NAME}"
: "${JENKINS_ROLE_ARN:?Configure JENKINS_ROLE_ARN}"

if aws eks describe-access-entry \
    --cluster-name "${EKS_CLUSTER_NAME}" \
    --principal-arn "${JENKINS_ROLE_ARN}" \
    --region "${AWS_REGION}" \
    --profile "${AWS_PROFILE}" >/dev/null 2>&1; then

    log_info "Jenkins access entry already exists"

else

    aws eks create-access-entry \
        --cluster-name "${EKS_CLUSTER_NAME}" \
        --principal-arn "${JENKINS_ROLE_ARN}" \
        --type STANDARD \
        --region "${AWS_REGION}" \
        --profile "${AWS_PROFILE}"

fi

aws eks associate-access-policy \
    --cluster-name "${EKS_CLUSTER_NAME}" \
    --principal-arn "${JENKINS_ROLE_ARN}" \
    --policy-arn arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy \
    --access-scope type=cluster \
    --region "${AWS_REGION}" \
    --profile "${AWS_PROFILE}"

log_success "Jenkins EKS access configured"
EOF