cd ~/app/optimusprime/automation

cat > infrastructure/15-jenkins.sh <<'EOF'
#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../utils/04-common.sh"
source "${SCRIPT_DIR}/../utils/05-terraform.sh"

init_common "15-jenkins"

validate_aws_account

JENKINS_DIR="${WORKSPACE_ROOT}/jenkins"

require_directory "${JENKINS_DIR}"

log_info "Starting Jenkins infrastructure deployment"

terraform_deploy "${JENKINS_DIR}"

log_success "Jenkins infrastructure deployment completed"
EOF