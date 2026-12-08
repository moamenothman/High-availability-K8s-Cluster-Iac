# High Availability Kubernetes Cluster on AWS

<p align="center">
  <strong>Infrastructure as Code | Configuration Management | Kubernetes | AWS</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/AWS-Cloud-orange?logo=amazonaws" alt="AWS">
  <img src="https://img.shields.io/badge/Terraform-IaC-7B42BC?logo=terraform" alt="Terraform">
  <img src="https://img.shields.io/badge/Ansible-Automation-EE0000?logo=ansible" alt="Ansible">
  <img src="https://img.shields.io/badge/Kubernetes-v1.37.3-326CE5?logo=kubernetes" alt="Kubernetes">
  <img src="https://img.shields.io/badge/Containerd-CRI-575757" alt="Containerd">
</p>

## Overview

This project provisions and configures a self-managed Kubernetes cluster on AWS using **Terraform** and **Ansible**.

The infrastructure is designed around a multi-control-plane Kubernetes architecture, with a Network Load Balancer providing a stable endpoint for the Kubernetes API server.

The entire provisioning workflow is automated through a deployment script that orchestrates infrastructure creation, Ansible inventory generation, node preparation, cluster initialization, and cluster validation.

The project focuses on infrastructure automation, Kubernetes cluster administration, repeatable deployments, and high-availability architecture fundamentals.

## Architecture
### AWS Infrastructure

The infrastructure is deployed across three Availability Zones in the AWS `eu-north-1` region.

- 1 VPC
- 3 Public Subnets across 3 Availability Zones
- 3 Kubernetes Control Plane EC2 instances
- 2 Kubernetes Worker EC2 instances
- 1 Internet Gateway
- 1 Network Load Balancer
- Security Groups for cluster communication, SSH access, and Kubernetes API traffic

### Kubernetes Architecture

- 3 Control Plane nodes in 3 Availability Zones
- 2 Worker nodes in 2 Availability Zones
- kubeadm-based cluster initialization and node joining
- Containerd as the container runtime
- Calico as the Container Network Interface (CNI)
- Stacked etcd topology managed by kubeadm
- AWS Network Load Balancer as the stable Kubernetes API endpoint

### Architecture Diagram

![HA](screenshots/High-Availability-Kubernetes-on-AWS.png)

## Technology Stack

| Technology | Purpose |
|---|---|
| AWS | Cloud infrastructure |
| Terraform | Infrastructure provisioning |
| Ansible | Configuration management and automation |
| Kubernetes | Container orchestration |
| kubeadm | Kubernetes cluster bootstrap |
| Containerd | Container runtime |
| Calico | Pod networking |
| AWS Network Load Balancer | Stable Kubernetes API endpoint |
| Ubuntu 24.04 LTS | Operating system |
| Bash | Deployment orchestration |

## Repository Structure

```text
.
├── ansible/
│   ├── ansible.cfg
│   ├── inventory/
│   │   └── group_vars/
│   │       └── all.yml
│   ├── playbooks/
│   │   ├── prepare.yml
│   │   ├── cluster.yml
│   │   └── reset_cluster.yml
│   └── roles/
│       ├── common/
│       ├── containerd/
│       ├── kubernetes/
│       ├── nlb_endpoint/
│       ├── kubeadm_init/
│       ├── kubeadm_join/
│       └── kubernetes_reset/
│
├── scripts/
│   ├── deploy-cluster.sh
│   ├── generate-ansible-inventory.sh
│   └── update-kubeconfig.sh
│
├── terraform/
│   ├── envs/
│   │   └── dev/
│   │       ├── main.tf
│   │       ├── variables.tf
│   │       ├── outputs.tf
│   │       ├── providers.tf
│   │       └── terraform.tfvars.example
│   │
│   └── modules/
│       ├── network/
│       ├── security/
│       ├── compute/
│       └── load-balancer/
│
└── screenshots/
    ├── running-playbook-prepare.png
    └── running-playbook-cluster.png
```

## Terraform Infrastructure

Terraform is organized into reusable modules to keep infrastructure resources separated by responsibility.

| Module | Responsibility |
|---|---|
| `network` | VPC, public subnets, Internet Gateway, routing |
| `security` | Security Groups and traffic restrictions |
| `compute` | EC2 instances and SSH key pair |
| `load-balancer` | Network Load Balancer, target group, listener |

### Network Design

The network module creates:

- A VPC using the `10.1.0.0/16` CIDR.
- Three public subnets distributed across three Availability Zones.
- An Internet Gateway.
- A public route table with a default route to the Internet Gateway.

### Compute Resources

The current Terraform configuration defines:

| Node Type | Count | Instance Type |
|---|---:|---|
| Control Plane | 3 | `t3.small` |
| Worker | 2 | `m7i-flex.large` (default variable) |

The instances use Ubuntu 24.04 LTS AMIs.

Root EBS volumes use encrypted `gp3` storage:

- Control Plane: 20 GiB per node.
- Worker: 40 GiB per node.

### Load Balancing

An AWS Network Load Balancer provides a stable endpoint for the Kubernetes API.

- Listener protocol: TCP
- Listener port: 6443
- Target group protocol: TCP
- Targets: Three Control Plane instances
- Health check: TCP
- Cross-zone load balancing: Enabled

The Kubernetes API endpoint is configured through the NLB DNS name.

## Security Design

The Terraform security module defines separate Security Groups for:

- Internal communication between Kubernetes nodes.
- SSH access restricted to the administrator CIDR.
- Kubernetes API access through the NLB.
- Control Plane API traffic from cluster nodes and the NLB.

Additional infrastructure considerations:

- Encrypted root EBS volumes.
- SSH key-based authentication.
- Kubernetes API access restricted through the configured administrator CIDR and VPC rules.
- No hardcoded AWS access keys in Terraform provider configuration.

## Ansible Automation

Ansible handles operating system preparation and Kubernetes cluster configuration.

### 1. Node Preparation

`prepare.yml` runs against all Kubernetes nodes and applies the following roles:

- `common`
- `nlb_endpoint`
- `containerd`
- `kubernetes`

This prepares the nodes with the required system configuration, container runtime, and Kubernetes packages.

### 2. Cluster Initialization

`cluster.yml` performs the following operations:

1. Initializes the primary Control Plane using kubeadm.
2. Configures the stable API endpoint.
3. Installs and verifies Calico.
4. Checks existing Kubernetes membership.
5. Validates local kubelet configuration against cluster membership.
6. Generates join credentials when additional nodes are missing.
7. Joins remaining Control Plane nodes sequentially.
8. Joins Worker nodes sequentially.
9. Waits for all cluster nodes to become Ready.

The playbook includes checks to detect inconsistent node join states rather than automatically resetting nodes.

### 3. Cluster Reset

A separate `reset_cluster.yml` playbook is available for cluster reset operations.

## Deployment Workflow

The `deploy-cluster.sh` script orchestrates the complete deployment process.

```mermaid
flowchart TD
    A["Start Deployment"] --> B["Check Prerequisites"]
    B --> C["Terraform ![Ansible Prepare Playbook](screenshots/running-playbook-prepare.png)"]
    C --> D["Terraform Plan"]
    D --> E{"Manual Approval"}
    E -->|Cancelled| X["Stop"]
    E -->|APPLY| F["Terraform Apply"]
    F --> G["Read Terraform Outputs"]
    G --> H["Generate Ansible Inventory"]
    H --> I["Wait for SSH Connectivity"]
    I --> J["Run Prepare Playbook"]
    J --> K["Run Cluster Playbook"]
    K --> L["Verify Kubernetes Nodes"]
    L --> M["Verify System Pods"]
    M --> N["Verify etcd Membership and Health"]
    N --> O["Deployment Completed"]
```

The deployment script requires explicit confirmation before creating AWS resources.

## Prerequisites

Install and configure the following tools on your local machine:

- Terraform >= 1.5
- AWS CLI
- Ansible
- Python 3
- kubectl
- jq
- OpenSSH client

You also need:

- An AWS account with appropriate permissions.
- AWS CLI credentials configured locally.
- An SSH key pair for EC2 access.
- An administrator public IP address in CIDR notation.

## Configuration

Navigate to the Terraform environment:

```bash
cd terraform/envs/dev
```

Create your local configuration file:

```bash
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars` and provide the required values:

```hcl
aws_region = "eu-north-1"

admin_cidr = "YOUR_PUBLIC_IP/32"

ssh_public_key_path = "~/.ssh/kubernetes-aws.pub"
```

Use the example file as the source of truth for all required Terraform variables.

Configure the SSH private key path if needed:

```bash
export K8S_SSH_PRIVATE_KEY="$HOME/.ssh/kubernetes-aws"
```

Make sure your AWS credentials are available through the AWS CLI or environment-based authentication.

## Deploy the Cluster

From the repository root:

```bash
chmod +x scripts/*.sh

./scripts/deploy-cluster.sh
```

Review the Terraform plan carefully.

When prompted, enter:

```text
APPLY
```

The script will then:

1. Provision AWS infrastructure.
2. Generate the Ansible inventory.
3. Wait for SSH connectivity.
4. Prepare all Kubernetes nodes.
5. Initialize and join the cluster.
6. Validate node readiness and etcd health.

## Access the Cluster

The deployment script generates a project-specific kubeconfig at:

```text
~/.kube/kubernetes-aws/config
```

Update Kubeconfig and Set Default Context:

```bash
./scripts/update-kubeconfig.sh
```
> **Warning:** This script changes your global default Kubernetes context to the project cluster.
>
> **Purpose:** Updates the NLB API endpoint, merges the project kubeconfig, and allows you to use `kubectl` without specifying `--kubeconfig` each time.

Use the project kubeconfig explicitly for the current terminal session only:

```bash
export KUBECONFIG="$HOME/.kube/kubernetes-aws/config"
```
This does not change your global default context or affect other terminal sessions.

Verify the cluster:

```bash
kubectl config current-context

kubectl get nodes -o wide

kubectl get pods -A
```

## Cluster Verification

The deployment workflow performs several checks:

- All five nodes must reach the `Ready` state.
- Kubernetes system pods must have ready containers.
- etcd membership must contain three members.
- All three etcd endpoints must report healthy.

These checks validate the cluster bootstrap and control-plane datastore health at deployment time.

## Destroy Infrastructure

AWS resources incur charges while running.

To remove the Terraform-managed infrastructure:

```bash
terraform -chdir=terraform/envs/dev destroy
```

Review the destruction plan and confirm only when you intend to remove the infrastructure.

This removes Terraform-managed AWS resources. Local project files and configuration remain on your machine.

## Cost Considerations

The cluster uses multiple EC2 instances, public networking, and a Network Load Balancer.

Running the complete environment continuously can incur significant AWS charges.

For development and portfolio work:

- Deploy the infrastructure only when needed.
- Destroy unused environments.
- Review EC2, EBS, load balancer, and data transfer costs.
- Check AWS billing and budgets regularly.

Actual costs depend on region, instance usage, storage, data transfer, and AWS pricing.

## Current Scope and Future Improvements

Potential future enhancements include:

- Private subnets and controlled egress.
- NAT Gateway or alternative egress architecture.
- More restrictive node-to-node Security Group rules.
- Remote Terraform state with locking.
- Automated infrastructure testing.
- Monitoring and observability integration.
- CI/CD integration for infrastructure changes.
- Workload deployment and application-level high-availability testing.

## Screenshots

### Ansible Node Prepare Playbook Running

![Ansible Prepare Playbook](screenshots/running-playbook-prepare.png)

### Kubernetes Cluster Playbook Running

![Ansible Cluster Playbook](screenshots/running-playbook-cluster.png)

### deploy cluster script running

![deploy cluster script running](screenshots/deploy-cluster.png)


### AWS Infrastructure

#### AWS Resources Overview

Shows the deployed EC2 instances and Network Load Balancer.

![AWS Resources Overview](screenshots/aws-dashboard(running-instances-and-loadbalancer).png)

#### Five Kubernetes EC2 Instances

Shows the five EC2 instances provisioned for the Kubernetes cluster.

![Five EC2 Instances](screenshots/5-ec2s-running(aws-dahboard).png)

#### Subnet Distribution Across Availability Zones

Shows the first part of the subnet distribution across three Availability Zones.

![Subnet Distribution - Part 1](screenshots/3-subnets-in-3-azs(aws-dashboard)part1.png)

Shows the remaining subnet and Availability Zone configuration.

![Subnet Distribution - Part 2](screenshots/3-subnets-in-3-azs(aws-dashboard)part2.png)

### Baseline Cluster Status

#### Kubernetes System Workloads

Shows the Kubernetes system pods running in the cluster.

![Kubernetes System Pods](screenshots/kube-system-running-pods.png)

#### etcd Pod Status

Shows the three etcd pods associated with the control-plane nodes.

![etcd Pods](screenshots/3-etcd-running-pods.png)

### Control Plane Failure Testing

#### Single Control Plane Failure

Shows the AWS console state after stopping a control-plane instance.

![Stopped Control Plane](screenshots/stopped-control-plane(aws-dashboard).png)

#### Multiple Control Plane Failures

Shows the AWS console state with two control-plane instances stopped.

![Two Stopped Control Planes](screenshots/2-stopped-control-planes(aws-dashboard).png)

#### Kubernetes Node Status During Failure

Shows the Kubernetes node status after stopping the first control-plane instance.

![Nodes After Stopping Control Plane 1](screenshots/get-nodes-after-stopping-cp1.png)

#### Kubernetes API Readiness During Failure

Shows the Kubernetes API readiness check during the control-plane failure test.

![API Readiness After Stopping Control Plane 1](screenshots/kubernetes-api-readiness-after-stopping-cp1.png)

#### Network Load Balancer Target Health

Shows the health status of the control-plane targets registered with the AWS Network Load Balancer.

![NLB Target Group Health](screenshots/NLB-Target-Group-Health(aws-dashboard).png)

### Recovery Testing

#### Restarting Control Plane Instances

Shows the process of starting the stopped control-plane instances again.

![Restarting Control Planes](screenshots/initializing-the-2-cps-again(aws-dashboard).png)

#### Cluster Recovery

Shows the Kubernetes cluster state after restarting the control-plane instances.

![Cluster Recovery](screenshots/recovery-after-starting-the-2-cps.png)

## Author

**Mo'men Mohamed Mahmoud Othman**

- GitHub: [@moamenothman](https://github.com/moamenothman)
- Project Repository: [High-availability-K8s-Cluster-Iac](https://github.com/moamenothman/High-availability-K8s-Cluster-Iac)

---

*This is a hands-on infrastructure automation project focused on building and managing a self-hosted Kubernetes cluster on AWS using Terraform, Ansible, and kubeadm.*
