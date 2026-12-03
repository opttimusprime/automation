while IFS='|' read -r filename relative_path; do

cat > "infrastructure/${filename}.sh" <<EOF
#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"

source "\${SCRIPT_DIR}/../utils/04-common.sh"
source "\${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "${filename}"

validate_aws_account

COMPONENT_DIR="\${TERRAFORM_ENV_ROOT}/${relative_path}"

require_directory "\${COMPONENT_DIR}"

log_info "Starting ${filename} deployment"

terraform_deploy "\${COMPONENT_DIR}"

log_success "${filename} deployment completed"
EOF

done <<'COMPONENTS'
17-acm|platform/security/acm
18-ecr-repos|platform/security/ecr-repos
20-shipping-db-init-irsa|platform/security/irsa/shipping-db-init
21-eso|platform/security/eso
22-cluster-secret-store|platform/security/cluster-secret-store
23-ebs-csi|platform/storage/ebs-csi
24-storageclass|platform/storage/storageclass
25-aws-load-balancer-controller|platform/networking/aws-load-balancer-controller
26-external-dns|platform/networking/external-dns
COMPONENTS