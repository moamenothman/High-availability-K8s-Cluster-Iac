#!/usr/bin/env bash
set -Eeuo pipefail

# ==========================================
# Kubernetes AWS Cluster - Full Deployment
# Terraform -> Inventory -> Prepare -> Cluster
# ==========================================

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TERRAFORM_DIR="$PROJECT_ROOT/terraform/envs/dev"
ANSIBLE_DIR="$PROJECT_ROOT/ansible"
INVENTORY_SCRIPT="$PROJECT_ROOT/scripts/generate-ansible-inventory.sh"
PLAN_FILE="$TERRAFORM_DIR/terraform.tfplan"

export ANSIBLE_CONFIG="$ANSIBLE_DIR/ansible.cfg"
export ANSIBLE_ROLES_PATH="$ANSIBLE_DIR/roles"

export K8S_SSH_PRIVATE_KEY="${K8S_SSH_PRIVATE_KEY:-$HOME/.ssh/kubernetes-aws}"

# Use a fresh known_hosts file for this deployment.
# This avoids stale EC2 host keys after infrastructure recreation.
SSH_KNOWN_HOSTS_FILE="$(mktemp "$HOME/.ssh/kubernetes-aws-known-hosts.XXXXXX")"
chmod 600 "$SSH_KNOWN_HOSTS_FILE"

export ANSIBLE_SSH_COMMON_ARGS="-o UserKnownHostsFile=$SSH_KNOWN_HOSTS_FILE -o StrictHostKeyChecking=accept-new"

log() {
    echo
    echo "=================================================="
    echo " $1"
    echo "=================================================="
}

fail() {
    echo
    echo "ERROR: $1" >&2
    exit 1
}

trap 'fail "Deployment stopped at line $LINENO. Check the error above."' ERR

# ==========================================
# 0. Prerequisites
# ==========================================

log "STEP 0: CHECK PREREQUISITES"

for cmd in terraform ansible-playbook ansible python3 jq aws ssh; do
    command -v "$cmd" >/dev/null 2>&1 || fail "$cmd is not installed or not in PATH."
done

[[ -f "$INVENTORY_SCRIPT" ]] || fail "Inventory generator not found."
[[ -f "$ANSIBLE_DIR/playbooks/prepare.yml" ]] || fail "prepare.yml not found."
[[ -f "$ANSIBLE_DIR/playbooks/cluster.yml" ]] || fail "cluster.yml not found."
[[ -f "$K8S_SSH_PRIVATE_KEY" ]] || fail "SSH private key not found: $K8S_SSH_PRIVATE_KEY"
[[ -f "${K8S_SSH_PRIVATE_KEY}.pub" ]] || echo "WARNING: SSH public key file not found beside private key."

echo "Project: $PROJECT_ROOT"
echo "Terraform: $TERRAFORM_DIR"
echo "SSH key: $K8S_SSH_PRIVATE_KEY"

# ==========================================
# 1. Terraform Init
# ==========================================

log "STEP 1: TERRAFORM INIT"

terraform -chdir="$TERRAFORM_DIR" init

# ==========================================
# 2. Terraform Plan
# ==========================================

log "STEP 2: TERRAFORM PLAN"

rm -f "$PLAN_FILE"

terraform -chdir="$TERRAFORM_DIR" plan -out="$PLAN_FILE"

echo
echo "Terraform plan saved to:"
echo "$PLAN_FILE"

# ==========================================
# 3. Manual Apply Approval
# ==========================================

log "STEP 3: APPLY APPROVAL"

echo "Review the Terraform plan above."
echo "This step will create AWS resources and incur charges."

read -r -p "Type APPLY to create the infrastructure: " APPROVAL

[[ "$APPROVAL" == "APPLY" ]] || fail "Apply cancelled by user."

# ==========================================
# 4. Terraform Apply
# ==========================================

log "STEP 4: TERRAFORM APPLY"

terraform -chdir="$TERRAFORM_DIR" apply "$PLAN_FILE"

rm -f "$PLAN_FILE"

# ==========================================
# 5. Read Terraform Outputs
# ==========================================

log "STEP 5: READ TERRAFORM OUTPUTS"

KUBERNETES_API_ENDPOINT="$(
    terraform -chdir="$TERRAFORM_DIR" output -raw nlb_dns_name
)"

[[ -n "$KUBERNETES_API_ENDPOINT" ]] || fail "Kubernetes API endpoint is empty."

export KUBERNETES_API_ENDPOINT

echo "Kubernetes API endpoint: https://${KUBERNETES_API_ENDPOINT}:6443"

# ==========================================
# 6. Generate Ansible Inventory
# ==========================================

log "STEP 6: GENERATE ANSIBLE INVENTORY"

bash "$INVENTORY_SCRIPT"

INVENTORY="$ANSIBLE_DIR/inventory/terraform.ini"

[[ -s "$INVENTORY" ]] || fail "Generated inventory is missing or empty."

ansible-inventory -i "$INVENTORY" --graph

# ==========================================
# 7. Wait for SSH Connectivity
# ==========================================

log "STEP 7: WAIT FOR SSH CONNECTIVITY"

ansible kubernetes \
    -i "$INVENTORY" \
    -m ansible.builtin.wait_for_connection \
    -a "timeout=300"

# ==========================================
# 8. Prepare Kubernetes Nodes
# ==========================================

log "STEP 8: ANSIBLE PREPARE PLAYBOOK"

ansible-playbook \
    -i "$INVENTORY" \
    "$ANSIBLE_DIR/playbooks/prepare.yml"

# ==========================================
# 9. Build Kubernetes Cluster
# ==========================================

log "STEP 9: ANSIBLE CLUSTER PLAYBOOK"

ansible-playbook \
    -i "$INVENTORY" \
    "$ANSIBLE_DIR/playbooks/cluster.yml"

# ==========================================
# 10. Final Verification
# ==========================================

log "STEP 10: VERIFY KUBERNETES CLUSTER"

KUBECONFIG_PATH="$HOME/.kube/kubernetes-aws/config"

[[ -s "$KUBECONFIG_PATH" ]] || fail "Kubeconfig was not generated."

export KUBECONFIG="$KUBECONFIG_PATH"

echo "========== CURRENT CONTEXT =========="
kubectl config current-context

echo
echo "========== NODES =========="

kubectl wait --for=condition=Ready nodes --all --timeout=10m
kubectl get nodes -o wide

NODE_COUNT="$(kubectl get nodes --no-headers | wc -l | tr -d ' ')"

[[ "$NODE_COUNT" -eq 5 ]] || fail "Expected 5 nodes, found $NODE_COUNT."

NOT_READY="$(kubectl get nodes --no-headers | awk '$2 != "Ready" {print $1}')"

[[ -z "$NOT_READY" ]] || fail "Some nodes are not Ready: $NOT_READY"

echo
echo "========== SYSTEM PODS =========="

kubectl get pods -n kube-system -o wide

UNHEALTHY_PODS="$(
    kubectl get pods -n kube-system -o json |
    jq -r '
      .items[]
      | select(.status.phase != "Succeeded")
      | select(
          ((.status.containerStatuses // []) | length) == 0
          or any(.status.containerStatuses[]?; .ready != true)
        )
      | "\(.metadata.name) phase=\(.status.phase) containers=\([.status.containerStatuses[]?.ready] | tostring)"
    '
)"

[[ -z "$UNHEALTHY_PODS" ]] || fail "System pods have containers that are not Ready: $UNHEALTHY_PODS"

echo
echo "========== ETCD ENDPOINT HEALTH =========="

ETCD_CERT_ARGS=(
    --endpoints=https://127.0.0.1:2379
    --cacert=/etc/kubernetes/pki/etcd/ca.crt
    --cert=/etc/kubernetes/pki/etcd/healthcheck-client.crt
    --key=/etc/kubernetes/pki/etcd/healthcheck-client.key
)

echo "Checking etcd membership..."

ETCD_MEMBERS_JSON="$(
    kubectl -n kube-system exec etcd-control-plane-1 -- \
        etcdctl "${ETCD_CERT_ARGS[@]}" member list -w json
)"

ETCD_MEMBERS="$(jq '.members | length' <<< "$ETCD_MEMBERS_JSON")"

echo "etcd members: $ETCD_MEMBERS"
[[ "$ETCD_MEMBERS" -eq 3 ]] || fail "Expected 3 etcd members, found $ETCD_MEMBERS."

echo
echo "Checking health of all etcd endpoints..."

ETCD_HEALTH="$(
    kubectl -n kube-system exec etcd-control-plane-1 -- \
        etcdctl "${ETCD_CERT_ARGS[@]}" endpoint health --cluster 2>&1
)" || {
    echo "$ETCD_HEALTH"
    fail "etcd endpoint health check failed."
}

echo "$ETCD_HEALTH"

HEALTHY_ETCD_ENDPOINTS="$(
    grep -c 'is healthy' <<< "$ETCD_HEALTH" || true
)"

[[ "$HEALTHY_ETCD_ENDPOINTS" -eq 3 ]] ||
    fail "Expected 3 healthy etcd endpoints, found $HEALTHY_ETCD_ENDPOINTS."

# ==========================================
# SUCCESS
# ==========================================

log "DEPLOYMENT COMPLETED SUCCESSFULLY"

echo "Infrastructure: AWS"
echo "Control Planes: 3"
echo "Workers: 2"
echo "Kubernetes API: $KUBERNETES_API_ENDPOINT"
echo "Kubeconfig: $KUBECONFIG_PATH"
echo
kubectl get nodes
