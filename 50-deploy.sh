#!/usr/bin/env bash

# RoboShop Master Deployment Script
# Execution: Laptop -> Workstation -> Jenkins -> Workstation

set -Eeuo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
WORKSPACE=$(dirname "$ROOT")

cd "$ROOT"

MODE=${1:---plan}
PHASE=${2:-all}

ACCOUNT=072128243585
REGION=ap-southeast-2
PROFILE=roboshop-new
CLUSTER=roboshop-dev-eks

export AWS_PROFILE="$PROFILE"
export AWS_REGION="$REGION"
export AWS_DEFAULT_REGION="$REGION"
export AWS_PAGER=""

# ==========================================================
# COMMON FUNCTIONS
# ==========================================================

fail() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

trap 'echo "Failed at line $LINENO; stop and inspect before retrying." >&2' ERR

case "$MODE" in
    --plan|--apply) ;;
    *) fail 'Usage: 50-deploy.sh --plan|--apply laptop|platform|jenkins|apps|all' ;;
esac

case "$PHASE" in
    laptop|platform|jenkins|apps|all) ;;
    *) fail 'Unknown phase' ;;
esac

[[ $MODE == --plan || $PHASE != all ]] \
    || fail 'Select a host-specific phase for apply'

active() {
    [[ $PHASE == all || $PHASE == "$1" ]]
}

checkpoint() {
    printf '\nCHECKPOINT: %s\n' "$*"

    [[ $MODE == --plan ]] && return 0

    local reply

    read -r -p 'Type VERIFIED to continue: ' reply

    [[ $reply == VERIFIED ]] \
        || fail 'Checkpoint not confirmed'
}

run() {
    local f=$1
    shift

    printf '\nRUN %s\n' "$f"

    [[ $MODE == --plan ]] && return 0

    [[ -f $f ]] || fail "Missing $f"

    bash -n "$f"
    bash "$f" "$@"
}

findscript() {
    local name=$1
    local -a matches=()

    mapfile -t matches < <(
        find "$ROOT" "$WORKSPACE" \
            -maxdepth 1 -type f -name "$name"

        find "$ROOT" \
            -mindepth 2 -maxdepth 2 \
            -type f -name "$name"
    )

    [[ ${#matches[@]} == 1 ]] \
        || fail "Expected one script named $name, found ${#matches[@]}"

    run "${matches[0]}" "${@:2}"
}

step() {
    if [[ $MODE == --plan ]]; then
        echo "RUN $1"
    else
        findscript "$@"
    fi
}

check() {
    printf 'CHECK %s\n' "$*"

    if [[ $MODE == --apply ]]; then
        "$@"
    fi
}

identity() {
    [[ $(aws sts get-caller-identity \
        --query Account \
        --output text) == "$ACCOUNT" ]] \
        || fail 'Wrong AWS account'
}

# ==========================================================
# AWS ACCOUNT VALIDATION
# ==========================================================

if [[ $MODE == --apply ]]; then

    command -v aws >/dev/null \
        || fail 'AWS CLI required'

    identity

    checkpoint "Confirm target account $ACCOUNT, region $REGION, host $(hostname), phase $PHASE. Existing scripts may create billable resources."

fi

# ==========================================================
# PHASE 1: LAPTOP
# ==========================================================

if active laptop; then

    checkpoint 'Review migration requirements; preserve old state and Jenkins backup. Run migration scripts only when source values differ.'

    checkpoint 'Run migrate-aws-region.sh, migrate-aws-account.sh, migrate-tf-state-bucket.sh using their documented arguments; review diffs. Skip already migrated values.'

    step sync-github-branches.sh --dry-run

    checkpoint 'Review branch synchronization plan'

    step sync-github-branches.sh --apply

    # Terraform account and backend protection

    checkpoint 'Review Terraform protection script arguments and target account/backend settings'

    step configure-terraform-account-protection.sh

    step configure-terraform-backend-protection.sh

    step sync-github-branches.sh --dry-run

    checkpoint 'Review protection changes before synchronization'

    step sync-github-branches.sh --apply

    # Configuration and account validation

    checkpoint 'Verify 01-dev.env through 07-jenkins.sh configuration/helpers and secure secrets; child scripts load their own helpers'

    step 08-validate-account.sh

    checkpoint 'Run 09-account-migration.sh only if still required, using its documented arguments; verify no conflicting duplicate replacements'

    # Bootstrap

    step 11-bootstrap.sh

    # SQL artifacts and DNS

    checkpoint 'Upload both Shipping SQL artifacts to target S3 bucket; verify object existence. Create public Route53 zone, update Hostinger nameservers, verify public delegation.'

    # ACM certificate

    step 17-acm.sh

    checkpoint 'Verify ACM ISSUED in target region; run 10-acm-migration.sh with documented arguments if required, update frontend ARN and synchronize branches'

    # VPC and workstation

    step 12-vpc.sh

    step 13-k8s-workstation.sh

    checkpoint 'SSH into workstation; verify cloud-init, tools and instance role; register GitHub SSH key, clone automation main and remaining repositories feature-01 per runbook; synchronize reviewed branches. Configure roboshop-new profile and verify STS. Copy this script to workstation.'

fi

# ==========================================================
# PHASE 2: WORKSTATION - INFRASTRUCTURE AND PLATFORM
# ==========================================================

if active platform; then

    checkpoint 'Run on workstation with private EKS connectivity; verify repository revisions and cloud-init success'

    # EKS cluster

    step 14-eks.sh

    check aws eks update-kubeconfig \
        --name "$CLUSTER" \
        --region "$REGION"

    check kubectl get nodes -o wide

    check kubectl get pods -A

    # Jenkins EC2

    step 15-jenkins.sh

    # Jenkins EKS access

    step 16-eks-jenkins-access.sh

    check aws eks list-access-entries \
        --cluster-name "$CLUSTER"

    check aws eks list-associated-access-policies \
        --cluster-name "$CLUSTER" \
        --principal-arn "arn:aws:iam::$ACCOUNT:role/roboshop-dev-jenkins-role"

    # ECR repositories

    step 18-ecr-repos.sh

    check aws ecr describe-repositories \
        --query 'repositories[].repositoryName' \
        --output table

    # AWS Secrets Manager

    step 19-secrets-manager.sh

    # Shipping DB initialization IRSA

    step 20-shipping-db-init-irsa.sh

    # External Secrets Operator

    step 21-eso.sh

    check kubectl get pods -n external-secrets

    check kubectl get sa -n external-secrets

    check helm list -n external-secrets

    # ClusterSecretStore

    step 22-cluster-secret-store.sh

    check kubectl wait \
        --for=condition=Ready \
        clustersecretstore/aws-secretsmanager \
        --timeout=120s

    # EBS CSI driver

    step 23-ebs-csi.sh

    check aws eks wait addon-active \
        --cluster-name "$CLUSTER" \
        --addon-name aws-ebs-csi-driver

    check kubectl get csidriver

    # StorageClass

    step 24-storageclass.sh

    check kubectl describe storageclass gp3

    # AWS Load Balancer Controller

    step 25-aws-load-balancer-controller.sh

    check kubectl rollout status \
        deployment/aws-load-balancer-controller \
        -n kube-system \
        --timeout=120s

    check kubectl get ingressclass

    # External DNS

    step 26-external-dns.sh

    check kubectl rollout status \
        deployment/external-dns \
        -n external-dns \
        --timeout=120s

    check kubectl logs \
        -n external-dns \
        deployment/external-dns \
        --tail=50

    # Prometheus, Grafana and Alertmanager

    step 60-monitoring.sh

    check kubectl get pods -n monitoring -o wide

    check kubectl get svc -n monitoring

    check kubectl get pvc -n monitoring

    check kubectl get ingress -n monitoring

    check helm list -n monitoring

    # Infrastructure and platform validation

    step 27-validate-infrastructure.sh

    step 28-validate-platform.sh

fi

# ==========================================================
# PHASE 3: JENKINS EC2
# ==========================================================

if active jenkins; then

    # Restore Jenkins backup

    checkpoint 'Run on Jenkins host. Transfer backup securely, verify checksum and archive, register SSH key, clone automation. Restore using reviewed 29-restore-jenkins.sh procedure with Jenkins stopped and all restored jobs disabled BEFORE startup. Do not blindly execute restore or enable triggers.'

    checkpoint 'Verify restored job count, ownership, plugins, credentials and Jenkins service; rotate exposed credentials.'

    # Configure Jenkins

    step 30-configure-jenkins.sh

    checkpoint 'Review SCM branches, target account/region, credentials and triggers; enable required jobs and create fresh API token securely. On workstation run 30-configure-jenkins.sh bastion if required.'

fi

# ==========================================================
# PHASE 4: WORKSTATION - APPLICATION DEPLOYMENT
# ==========================================================

if active apps; then

    checkpoint 'Run on workstation; confirm Jenkins restoration/configuration completed and no automatic builds are running. Keep 8080 restricted.'

    # Verify Jenkins

    step 31-verify-jenkins.sh

    if [[ $MODE == --apply ]]; then

        identity

        aws eks update-kubeconfig \
            --name "$CLUSTER" \
            --region "$REGION"

    fi

    # Application deployment order

    for app in \
        mongodb \
        redis \
        mysql \
        rabbitmq \
        catalogue \
        user \
        cart \
        shipping \
        payment \
        frontend
    do

        # Shipping database initialization

        if [[ $app == shipping ]]; then

            checkpoint 'Confirm MySQL ready and shipping SQL artifacts present; inspect existing cities database before running non-idempotent initialization. If already initialized, do not rerun: stop and validate manually.'

            step 39-shipping-db-init.sh

            check kubectl wait \
                -n mysql \
                --for=condition=complete \
                job/shipping-db-init \
                --timeout=600s

        fi

        # Trigger Jenkins CI/CD

        checkpoint "Trigger rs-$app-ci in Jenkins; wait for THIS build and its downstream rs-$app-cd to succeed. Verify application dependencies before continuing."

        # Identify Kubernetes workload

        case "$app" in

            mongodb|redis|mysql|rabbitmq)
                kind=statefulset
                ;;

            *)
                kind=deployment
                ;;

        esac

        # Verify application rollout

        check kubectl rollout status \
            "$kind/$app" \
            -n "$app" \
            --timeout=900s

        check kubectl get pods -n "$app"

    done

    # Final application validation

    step 43-validate-applications.sh

    step 44-validate-frontend.sh

    checkpoint 'Verify HTTPS, login, cart, shipping cost and payment purchase flow; Dispatch excluded.'

fi

# ==========================================================
# COMPLETION
# ==========================================================

printf '\n%s phase %s finished.\n' "$MODE" "$PHASE"
