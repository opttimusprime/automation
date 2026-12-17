#!/usr/bin/env bash

# ============================================================
# SHARED EKS NODE GROUP SCALING UTILITIES
# ============================================================

EKS_WAIT_TIMEOUT=900
EKS_POLL_INTERVAL=15

# ============================================================
# AWS EKS COMMAND WRAPPER
# ============================================================

eks_aws() {
    aws eks "$@" \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}"
}

# ============================================================
# DISCOVER AZ-SPECIFIC NODE GROUPS
# ============================================================

discover_eks_nodegroups() {

    local nodegroups
    local group
    local -a groups=()
    local -a matches_a=()
    local -a matches_b=()

    : "${EKS_NODEGROUP_A_PREFIX:?Missing AZ-A prefix}"
    : "${EKS_NODEGROUP_B_PREFIX:?Missing AZ-B prefix}"

    log_info "Discovering EKS node groups"

    nodegroups="$(eks_aws list-nodegroups \
        --cluster-name "${EKS_CLUSTER_NAME}" \
        --query 'nodegroups[]' \
        --output text)" \
        || die "Unable to discover EKS node groups"

    read -r -a groups <<< "${nodegroups}"

    for group in "${groups[@]}"; do

        case "${group}" in

            "${EKS_NODEGROUP_A_PREFIX}"|"${EKS_NODEGROUP_A_PREFIX}"-*)
                matches_a+=("${group}")
                ;;

            "${EKS_NODEGROUP_B_PREFIX}"|"${EKS_NODEGROUP_B_PREFIX}"-*)
                matches_b+=("${group}")
                ;;

        esac

    done

    [[ "${#matches_a[@]}" -eq 1 ]] \
        || die "Expected exactly one AZ-A node group"

    [[ "${#matches_b[@]}" -eq 1 ]] \
        || die "Expected exactly one AZ-B node group"

    [[ "${#groups[@]}" -eq 2 ]] \
        || die "Unexpected additional EKS node groups"

    NODEGROUP_A="${matches_a[0]}"
    NODEGROUP_B="${matches_b[0]}"

    log_info "AZ-A node group: ${NODEGROUP_A}"
    log_info "AZ-B node group: ${NODEGROUP_B}"
}

# ============================================================
# VALIDATE SCALING CONFIGURATION
# ============================================================

validate_eks_scaling() {

    local value

    for value in \
        "${EKS_MIN_SIZE:-}" \
        "${EKS_MAX_SIZE:-}" \
        "${EKS_NODEGROUP_A_DESIRED_SIZE:-}" \
        "${EKS_NODEGROUP_B_DESIRED_SIZE:-}"
    do
        [[ "${value}" =~ ^(0|[1-9][0-9]*)$ ]] \
            || die "Invalid EKS scaling configuration"
    done

    (( EKS_MIN_SIZE == 0 )) \
        || die "Minimum size must be zero"

    (( EKS_NODEGROUP_A_DESIRED_SIZE >= 1 &&
       EKS_NODEGROUP_A_DESIRED_SIZE <= EKS_MAX_SIZE )) \
        || die "Invalid AZ-A desired size"

    (( EKS_NODEGROUP_B_DESIRED_SIZE >= 1 &&
       EKS_NODEGROUP_B_DESIRED_SIZE <= EKS_MAX_SIZE )) \
        || die "Invalid AZ-B desired size"
}

# ============================================================
# WAIT FOR AWS EKS UPDATE
# ============================================================

wait_eks_update() {

    local group="$1"
    local update_id="$2"
    local status
    local deadline=$((SECONDS + EKS_WAIT_TIMEOUT))

    while true; do

        status="$(eks_aws describe-update \
            --name "${EKS_CLUSTER_NAME}" \
            --nodegroup-name "${group}" \
            --update-id "${update_id}" \
            --query 'update.status' \
            --output text)" \
            || die "Unable to describe EKS update"

        log_info "${group}: ${status}"

        case "${status}" in

            Successful)
                return 0
                ;;

            Failed|Cancelled)
                die "${group}: update ${status}"
                ;;

        esac

        (( SECONDS < deadline )) \
            || die "Timed out waiting for ${group}"

        sleep "${EKS_POLL_INTERVAL}"

    done
}

# ============================================================
# UPDATE NODE GROUP SCALING
# ============================================================

scale_eks_nodegroup() {

    local group="$1"
    local desired="$2"
    local update_id
    local current
    local expected

    expected="${EKS_MIN_SIZE} ${EKS_MAX_SIZE} ${desired}"

    current="$(eks_aws describe-nodegroup \
        --cluster-name "${EKS_CLUSTER_NAME}" \
        --nodegroup-name "${group}" \
        --query 'nodegroup.scalingConfig.[minSize,maxSize,desiredSize]' \
        --output text)" \
        || die "Unable to describe ${group}"

    current="$(echo "${current}" | xargs)"

    if [[ "${current}" == "${expected}" ]]; then

        log_info "${group}: scaling already configured"

        return 0

    fi

    log_info "Scaling ${group} to ${desired} nodes"

    update_id="$(eks_aws update-nodegroup-config \
        --cluster-name "${EKS_CLUSTER_NAME}" \
        --nodegroup-name "${group}" \
        --scaling-config \
        "minSize=${EKS_MIN_SIZE},maxSize=${EKS_MAX_SIZE},desiredSize=${desired}" \
        --query 'update.id' \
        --output text)" \
        || die "Unable to scale ${group}"

    [[ -n "${update_id}" && "${update_id}" != "None" ]] \
        || die "Invalid EKS update ID"

    log_info "Update ID: ${update_id}"

    wait_eks_update "${group}" "${update_id}"
}

# ============================================================
# DISPLAY NODE GROUP CONFIGURATION
# ============================================================

show_eks_nodegroup() {

    local group="$1"

    eks_aws describe-nodegroup \
        --cluster-name "${EKS_CLUSTER_NAME}" \
        --nodegroup-name "${group}" \
        --query 'nodegroup.{Name:nodegroupName,Status:status,Min:scalingConfig.minSize,Max:scalingConfig.maxSize,Desired:scalingConfig.desiredSize}' \
        --output table
}
