#!/usr/bin/env bash

set -Eeuo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TERRAFORM_DIR="$PROJECT_ROOT/terraform/envs/dev"

KUBECONFIG_FILE="${KUBECONFIG:-$HOME/.kube/kubernetes-aws/config}"

log() {
    echo
    echo "========== $1 =========="
}

fail() {
    echo "ERROR: $1" >&2
    exit 1
}

command -v terraform >/dev/null 2>&1 || fail "Terraform is not installed."
command -v kubectl >/dev/null 2>&1 || fail "kubectl is not installed."
command -v getent >/dev/null 2>&1 || fail "getent is not available."

[[ -f "$KUBECONFIG_FILE" ]] ||
    fail "Kubeconfig file not found: $KUBECONFIG_FILE"

log "READING CURRENT NLB DNS"

NLB_DNS="$(
    terraform -chdir="$TERRAFORM_DIR" output -raw nlb_dns_name
)" || fail "Could not read nlb_dns_name from Terraform."

[[ -n "$NLB_DNS" ]] || fail "NLB DNS output is empty."

echo "NLB DNS: $NLB_DNS"

log "CHECKING NLB DNS RESOLUTION"

getent ahostsv4 "$NLB_DNS" ||
    fail "NLB DNS is not resolving yet. Check AWS NLB status and DNS."

log "READING KUBECONFIG CLUSTER"

CLUSTER_NAME="$(
    kubectl --kubeconfig="$KUBECONFIG_FILE" \
        config view --minify \
        -o jsonpath='{.clusters[0].name}'
)"

[[ -n "$CLUSTER_NAME" ]] ||
    fail "Could not identify the current kubeconfig cluster."

echo "Cluster: $CLUSTER_NAME"

log "UPDATING API SERVER ADDRESS"

kubectl --kubeconfig="$KUBECONFIG_FILE" \
    config set-cluster "$CLUSTER_NAME" \
    --server="https://${NLB_DNS}:6443"

export KUBECONFIG="$KUBECONFIG_FILE"

log "VERIFYING API SERVER"

kubectl config view --minify \
    -o jsonpath='{.clusters[0].cluster.server}'
echo

log "WAITING FOR KUBERNETES API"

kubectl wait --for=condition=Ready nodes --all --timeout=180s ||
    fail "Could not verify Kubernetes nodes. Check API connectivity and cluster health."

log "KUBERNETES NODES"

kubectl get nodes -o wide

log "MERGING PROJECT KUBECONFIG INTO GLOBAL CONFIG"

GLOBAL_KUBECONFIG="$HOME/.kube/config"
mkdir -p "$HOME/.kube"

if [[ -f "$GLOBAL_KUBECONFIG" ]]; then
    BACKUP="$GLOBAL_KUBECONFIG.before-kubernetes-aws"
    if [[ ! -f "$BACKUP" ]]; then
        cp -p "$GLOBAL_KUBECONFIG" "$BACKUP"
        echo "Backup created: $BACKUP"
    fi
fi

PROJECT_CONTEXT="$(
    kubectl --kubeconfig="$KUBECONFIG_FILE" config current-context
)"

[[ -n "$PROJECT_CONTEXT" ]] ||
    fail "Project context is empty."

TEMP_CONFIG="$(mktemp "$HOME/.kube/config.XXXXXX")"

if [[ -f "$GLOBAL_KUBECONFIG" ]]; then
    KUBECONFIG="$KUBECONFIG_FILE:$GLOBAL_KUBECONFIG" \
        kubectl config view --raw --flatten > "$TEMP_CONFIG" ||
        fail "Could not merge kubeconfig files."
else
    kubectl --kubeconfig="$KUBECONFIG_FILE" \
        config view --raw --flatten > "$TEMP_CONFIG" ||
        fail "Could not prepare global kubeconfig."
fi

chmod 600 "$TEMP_CONFIG"
mv "$TEMP_CONFIG" "$GLOBAL_KUBECONFIG"

log "SETTING PROJECT CONTEXT AS GLOBAL DEFAULT"

kubectl --kubeconfig="$GLOBAL_KUBECONFIG" \
    config use-context "$PROJECT_CONTEXT"

log "VERIFYING GLOBAL DEFAULT CONFIG"

kubectl --kubeconfig="$GLOBAL_KUBECONFIG" config current-context

kubectl --kubeconfig="$GLOBAL_KUBECONFIG" \
    wait --for=condition=Ready nodes --all --timeout=180s ||
    fail "Global kubeconfig connectivity check failed."

kubectl --kubeconfig="$GLOBAL_KUBECONFIG" get nodes -o wide

log "KUBECONFIG UPDATE COMPLETED"
