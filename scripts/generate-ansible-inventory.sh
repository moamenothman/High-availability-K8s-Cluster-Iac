#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TERRAFORM_DIR="$PROJECT_ROOT/terraform/envs/dev"
INVENTORY_DIR="$PROJECT_ROOT/ansible/inventory"
INVENTORY_FILE="$INVENTORY_DIR/terraform.ini"

command -v terraform >/dev/null 2>&1 || {
  echo "ERROR: Terraform is not installed or not in PATH." >&2
  exit 1
}

command -v jq >/dev/null 2>&1 || {
  echo "ERROR: jq is required. Install it with: sudo apt install jq" >&2
  exit 1
}

OUTPUTS="$(terraform -chdir="$TERRAFORM_DIR" output -json)"

get_output() {
  jq -er --arg name "$1" '.[$name].value | arrays' <<< "$OUTPUTS"
}

CP_PUBLIC="$(get_output control_plane_public_ips)"
CP_PRIVATE="$(get_output control_plane_private_ips)"
WORKER_PUBLIC="$(get_output worker_public_ips)"
WORKER_PRIVATE="$(get_output worker_private_ips)"

[[ "$(jq 'length' <<< "$CP_PUBLIC")" -eq "$(jq 'length' <<< "$CP_PRIVATE")" ]] || {
  echo "ERROR: Control Plane public/private IP counts do not match." >&2
  exit 1
}

[[ "$(jq 'length' <<< "$WORKER_PUBLIC")" -eq "$(jq 'length' <<< "$WORKER_PRIVATE")" ]] || {
  echo "ERROR: Worker public/private IP counts do not match." >&2
  exit 1
}

[[ "$(jq "length" <<< "$CP_PUBLIC")" -eq 3 ]] || { echo "ERROR: Expected 3 Control Planes." >&2; exit 1; }
[[ "$(jq "length" <<< "$WORKER_PUBLIC")" -eq 2 ]] || { echo "ERROR: Expected 2 Workers." >&2; exit 1; }

mkdir -p "$INVENTORY_DIR"

{
  echo "[control_plane]"
  jq -r --argjson private "$CP_PRIVATE" \
    'to_entries[] | "control-plane-\(.key + 1) ansible_host=\(.value) private_ip=\($private[.key])"' \
    <<< "$CP_PUBLIC"

  echo
  echo "[workers]"
  jq -r --argjson private "$WORKER_PRIVATE" \
    'to_entries[] | "worker-\(.key + 1) ansible_host=\(.value) private_ip=\($private[.key])"' \
    <<< "$WORKER_PUBLIC"

  echo
  echo "[kubernetes:children]"
  echo "control_plane"
  echo "workers"
} > "$INVENTORY_FILE"

chmod 600 "$INVENTORY_FILE"

echo "Ansible inventory generated successfully:"
echo "$INVENTORY_FILE"
cat "$INVENTORY_FILE"
