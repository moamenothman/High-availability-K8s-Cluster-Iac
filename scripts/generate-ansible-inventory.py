#!/usr/bin/env python3
"""Generate Ansible INI inventory from the dev Terraform outputs."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TERRAFORM_DIR = ROOT / "terraform" / "envs" / "dev"
OUTPUT = ROOT / "ansible" / "inventory" / "terraform.ini"


def main() -> int:
    try:
        result = subprocess.run(
            ["terraform", f"-chdir={TERRAFORM_DIR}", "output", "-json"],
            check=True,
            capture_output=True,
            text=True,
        )
        outputs = json.loads(result.stdout)
        control_public = outputs["control_plane_public_ips"]["value"]
        control_private = outputs["control_plane_private_ips"]["value"]
        worker_public = outputs["worker_public_ips"]["value"]
        worker_private = outputs["worker_private_ips"]["value"]
    except (subprocess.CalledProcessError, FileNotFoundError, KeyError, json.JSONDecodeError) as exc:
        detail = getattr(exc, "stderr", None) or str(exc)
        print(f"Unable to read Terraform outputs: {detail.strip()}", file=sys.stderr)
        return 1

    if len(control_public) != 3 or len(control_private) != 3 or len(worker_public) != 2 or len(worker_private) != 2:
        print("Expected Terraform outputs for 3 control planes and 2 workers.", file=sys.stderr)
        return 1

    lines = [
        "[control_plane]",
        *[
            f"control-plane-{index} ansible_host={public} private_ip={private}"
            for index, (public, private) in enumerate(zip(control_public, control_private), 1)
        ],
        "",
        "[workers]",
        *[
            f"worker-{index} ansible_host={public} private_ip={private}"
            for index, (public, private) in enumerate(zip(worker_public, worker_private), 1)
        ],
        "",
        "[haproxy]",
        "worker-1",
        "",
        "[kubernetes:children]",
        "control_plane",
        "workers",
        "",
    ]
    OUTPUT.write_text("\n".join(lines), encoding="utf-8")
    print(f"Wrote inventory: {OUTPUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
