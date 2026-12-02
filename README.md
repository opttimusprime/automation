# RoboShop — Master Automation Execution Guide

**Environment:** dev  
**AWS Region:** ap-southeast-2
**Automation Language:** Bash Shell Scripting  
**Infrastructure Provisioning:** Terraform

---

## 00. Bootstrap AWS Setup

### Objective

Prepare the AWS account and Terraform remote backend required to provision the entire RoboShop infrastructure.

### 1. Manual Activities

1. Create a new AWS account.
2. Configure an IAM identity with AdministratorAccess for the lab environment.
3. Configure AWS CLI authentication on the laptop.

   ```bash
   aws configure
   ```

   Prefer IAM Identity Center or temporary credentials where possible.

4. Verify AWS authentication and account ID.

   ```bash
   aws sts get-caller-identity
   ```

5. Navigate to the automation repository.

   ```bash
   cd ~/app/optimusprime/automation
   ```

6. Verify the configuration in `config/01-dev.env`.

   ```bash
   TF_STATE_BUCKET="roboshop-tf-state-optimusprime"
   TF_LOCK_TABLE="roboshop-tf-lock"
   AWS_REGION="ap-southeast-2"
   ```

7. Validate the bootstrap shell script.

   ```bash
   bash -n infrastructure/11-bootstrap.sh
   ```

8. Execute the bootstrap shell script.

   ```bash
   bash infrastructure/11-bootstrap.sh
   ```

### 2. Automated Activities — 11-bootstrap.sh

- Verify AWS CLI installation.
- Verify AWS authentication.
- Dynamically retrieve the AWS account ID.
- Check S3 bucket availability and ownership.
- Create the S3 bucket if required.
- Enable S3 versioning.
- Enable S3 server-side encryption.
- Block all S3 public access.
- Create the DynamoDB locking table if required.
- Wait until the DynamoDB table becomes active.
- Validate the DynamoDB partition key configuration.

### 3. AWS Resource Configuration

| Parameter | Configuration |
|---|---|
| AWS region | ap-southeast-2 |
| S3 bucket | roboshop-tf-state-optimusprime |
| S3 versioning | Enabled |
| S3 encryption | Enabled (SSE-S3) |
| S3 public access | Blocked |
| DynamoDB table | roboshop-tf-lock |
| Partition key | LockID |
| Data type | String |
| Billing mode | On-demand |
| AWS account ID | Dynamically retrieved |

### 4. Verification Commands

Verify S3 bucket versioning:

```bash
aws s3api get-bucket-versioning \
  --bucket roboshop-tf-state-optimusprime
```

Verify S3 public access blocking:

```bash
aws s3api get-public-access-block \
  --bucket roboshop-tf-state-optimusprime
```

Verify S3 encryption:

```bash
aws s3api get-bucket-encryption \
  --bucket roboshop-tf-state-optimusprime
```

Verify DynamoDB table:

```bash
aws dynamodb describe-table \
  --table-name roboshop-tf-lock \
  --region ap-southeast-2
```

### 5. Important Considerations

- Do not hardcode AWS credentials or account IDs.
- Reuse existing Terraform `backend.hcl` files.
- Preserve existing Terraform state.
- S3 bucket names are globally unique.
- When switching AWS accounts, change the bucket name if necessary and reconfigure Terraform without migrating the old account's state.
- AdministratorAccess is intended for the lab environment only.

### 6. Implementation Status

- Bash syntax validation: Successful
- Bootstrap script execution: Successful
- Existing S3 bucket: Reused
- Existing DynamoDB table: Reused
- S3 security configuration: Applied successfully
- DynamoDB key schema validation: Successful
- Tested on: 29-Nov-2026
- Fresh AWS account testing: Pending

**Status: Successfully executed in the existing AWS account.**



---------------------------------------------------------------------------------------
---------------------------------------------------------------------------------------
## Stage 01 — VPC and Networking Automation
---------------------------------------------------------------------------------------
---------------------------------------------------------------------------------------

### 1. Objective

Automate the provisioning and management of RoboShop VPC and networking infrastructure using Bash and Terraform.

### 2. Script Location

`infrastructure/12-vpc.sh`

### 3. Prerequisites

- AWS CLI installed and configured.
- Terraform installed.
- Stage 00 AWS Bootstrap completed.
- Terraform repository available locally.
- Backend configuration available in `backend.hcl`.
- Environment configuration available in `config/01-dev.env`.

### 4. Infrastructure Components

- VPC — 10.10.0.0/16
- Two public subnets
- Two private subnets
- Internet Gateway
- NAT Gateway
- Elastic IP
- Public and private route tables
- Route table associations

### 5. Automation Workflow

1. Load centralized environment configuration.
2. Configure execution logging.
3. Verify AWS CLI and Terraform installation.
4. Verify AWS authentication and confirm account ID.
5. Locate the Terraform VPC directory dynamically.
6. Verify the S3 backend and DynamoDB lock table.
7. Initialize Terraform using the existing backend configuration.
8. Validate Terraform configuration.
9. Generate and save a Terraform execution plan.
10. Request manual approval.
11. Apply the approved Terraform plan.
12. Display Terraform outputs.
13. Remove the temporary execution plan.

### 6. Execution

From the automation repository root:

```bash
bash infrastructure/12-vpc.sh
```

Verify the AWS account ID and review the Terraform plan before approving the apply operation.

### 7. Logging

Execution logs are stored in:

```text
logs/vpc-YYYYMMDD-HHMMSS.log
```

### 8. Implementation Status

- Bash syntax validation: Successful
- Terraform initialization: Successful
- Terraform validation: Successful
- Terraform plan: Successful
- Terraform apply: Successful
- Resources added: 0
- Resources changed: 0
- Resources destroyed: 0
- Existing infrastructure: Successfully reused
- Terraform output update: Successful
- Tested on: 29-Nov-2026
- Fresh AWS account testing: Pending

**Status: Successfully completed in the existing AWS account.**

---


---

## Stage 02 — K8s Workstation Automation

### 1. Objective

Automate the provisioning and configuration of the Kubernetes workstation (Bastion EC2 instance) using Bash and Terraform.

The workstation acts as a centralized administration machine for managing AWS infrastructure, Amazon EKS, Kubernetes resources, Helm charts and RoboShop application deployments.

### 2. Script Location

`infrastructure/13-k8s-workstation.sh`

Terraform working directory:

```text
terraform-eks/envs/dev/bootstrap/k8s-workstation/
```

### 3. Prerequisites

- AWS CLI installed and configured.
- Terraform installed.
- Stage 00 — AWS Bootstrap completed.
- Stage 01 — VPC and Networking Automation completed.
- S3 remote backend available.
- DynamoDB locking table available and active.
- VPC Terraform remote state available.
- Terraform repository available locally.
- Environment configuration available in `config/01-dev.env`.
- EC2 key pair available in the target AWS account and region.

Required EC2 key pair:

```text
roboshop-dev-bastion-keypair
```

Verify the key pair:

```bash
aws ec2 describe-key-pairs \
  --key-names roboshop-dev-bastion-keypair \
  --region ap-southeast-2
```

If the key pair does not exist, create or import it before executing the workstation automation script.

### 4. Infrastructure Components

- EC2 instance — Kubernetes workstation
- Amazon Linux 2023 AMI
- IAM role
- IAM policy attachment
- IAM instance profile
- Security group
- Encrypted EBS root volume
- Public subnet association
- Public IP address
- EC2 user-data configuration

### 5. Infrastructure Configuration

| Parameter | Configuration |
|---|---|
| Project | roboshop |
| Environment | dev |
| AWS region | ap-southeast-2 |
| Operating system | Amazon Linux 2023 |
| Architecture | x86_64 |
| Instance type | c7i-flex.large |
| Root volume size | 30 GB |
| Root volume type | gp3 |
| EBS encryption | Enabled |
| Subnet | First public subnet |
| Public IP | Enabled |
| SSH port | 22 |
| SSH source | Public IP from VPC Terraform output |
| IAM policy | AdministratorAccess |
| IAM role | roboshop-dev-k8s-workstation-role |
| Key pair | roboshop-dev-bastion-keypair |
| AMI selection | Latest matching AMI |

### 6. Workstation Software Configuration

The EC2 user-data script automatically installs and configures the following tools.

| Software | Version / Configuration |
|---|---|
| Git | Installed |
| AWS CLI | Installed if unavailable |
| Terraform | 1.10.1 |
| Docker | Installed and enabled |
| kubectl | 1.35.0 |
| Helm | 3.19.0 |
| eksctl | Latest release |
| unzip | Installed |
| wget | Installed |
| tar | Installed |

These tools are required for managing AWS infrastructure, Kubernetes clusters, container images and application deployments.

### 7. Terraform Remote State Configuration

The workstation Terraform configuration retrieves the required VPC networking information from the VPC remote state.

**VPC remote state:**

```text
roboshop/dev/bootstrap/vpc/terraform.tfstate
```

**Workstation remote state:**

```text
roboshop/dev/bootstrap/k8s-workstation/terraform.tfstate
```

| Parameter | Configuration |
|---|---|
| Backend | S3 |
| S3 bucket | roboshop-tf-state-optimusprime |
| DynamoDB table | roboshop-tf-lock |
| Region | ap-southeast-2 |
| Encryption | Enabled |

### 8. Automation Workflow

1. Load centralized environment configuration.
2. Configure timestamp-based execution logging.
3. Configure strict error handling.
4. Verify AWS CLI and Terraform installation.
5. Verify AWS authentication.
6. Dynamically retrieve the AWS account ID.
7. Locate the workstation Terraform directory.
8. Verify S3 backend availability and ownership.
9. Verify DynamoDB lock table status.
10. Verify VPC Terraform remote state availability.
11. Verify the required EC2 key pair.
12. Initialize Terraform using the existing backend configuration.
13. Check Terraform formatting recursively.
14. Validate Terraform configuration.
15. Generate and save a Terraform execution plan.
16. Automatically apply the saved Terraform plan.
17. Display Terraform outputs.
18. Display execution completion status.

No manual approval is required during script execution.

### 9. Terraform Commands

Initialize Terraform:

```bash
terraform init \
  -backend-config=backend.hcl \
  -input=false
```

Check Terraform formatting:

```bash
terraform fmt -check -recursive
```

Validate Terraform configuration:

```bash
terraform validate
```

Generate the execution plan:

```bash
terraform plan \
  -input=false \
  -out=workstation.tfplan
```

Apply the saved execution plan:

```bash
terraform apply \
  -input=false \
  workstation.tfplan
```

Display Terraform outputs:

```bash
terraform output
```

Terraform automatically applies the saved execution plan without requesting manual approval.

### 10. Execution

Navigate to the automation repository:

```bash
cd ~/app/optimusprime/automation
```

Validate the shell script:

```bash
bash -n infrastructure/13-k8s-workstation.sh
```

Verify the script file:

```bash
ls -lh infrastructure/13-k8s-workstation.sh
```

Execute the workstation automation script when ready to provision infrastructure:

```bash
bash infrastructure/13-k8s-workstation.sh
```

The script automatically performs all prerequisite checks and Terraform provisioning activities without manual intervention.

### 11. Terraform Outputs

| Output | Description |
|---|---|
| k8s_workstation_role_arn | Workstation IAM role ARN |
| k8s_workstation_security_group_id | Workstation security group ID |
| k8s_workstation_public_ip | Workstation public IP address |
| k8s_workstation_instance_id | Workstation EC2 instance ID |

### 12. Verification Commands

Verify workstation remote state:

```bash
aws s3api head-object \
  --bucket roboshop-tf-state-optimusprime \
  --key roboshop/dev/bootstrap/k8s-workstation/terraform.tfstate \
  --region ap-southeast-2
```

Navigate to the Terraform working directory:

```bash
cd ~/app/optimusprime/terraform-eks/envs/dev/bootstrap/k8s-workstation
```

Retrieve the workstation public IP:

```bash
terraform output -raw k8s_workstation_public_ip
```

Retrieve the workstation instance ID:

```bash
terraform output -raw k8s_workstation_instance_id
```

Verify EC2 instance status:

```bash
aws ec2 describe-instance-status \
  --instance-ids "$(terraform output -raw k8s_workstation_instance_id)" \
  --include-all-instances \
  --region ap-southeast-2
```

Connect to the workstation:

```bash
ssh -i /path/to/roboshop-dev-bastion-keypair.pem \
  ec2-user@<WORKSTATION_PUBLIC_IP>
```

Verify user-data execution:

```bash
sudo cloud-init status --wait
```

Check user-data logs:

```bash
sudo tail -100 /var/log/cloud-init-output.log
```

Verify installed software:

```bash
git --version
aws --version
terraform version
docker --version
kubectl version --client
helm version
eksctl version
```

Verify Docker service:

```bash
sudo systemctl status docker
```

Verify workstation IAM authentication:

```bash
aws sts get-caller-identity
```

### 13. Logging

Execution logs are stored in:

```text
logs/02-k8s-workstation-YYYYMMDD-HHMMSS.log
```

The script captures both standard output and standard error and displays them in the terminal while writing them to the log file.

Expected successful completion message:

```text
[SUCCESS] Workstation infrastructure applied
```

### 14. Important Considerations

- Stage 00 and Stage 01 must be completed before executing Stage 02.
- The EC2 key pair must exist in the target AWS account and region.
- Do not commit private key files, AWS credentials, Terraform state files or Terraform execution plans to GitHub.
- AdministratorAccess is intended for the lab environment only.
- Manual approval prompts have been removed.
- Terraform automatically applies the generated execution plan.
- The latest AMI selection may trigger replacement of an existing workstation.
- Do not execute workstation replacement from the workstation itself.
- Terraform apply completion does not guarantee successful user-data execution.
- Verify cloud-init status and installed software before proceeding to EKS provisioning.
- When switching AWS accounts, update backend configurations, remote state references and account-specific resources as required.
- The current script retrieves the AWS account ID dynamically but does not compare it against a predefined expected account ID.
- The current script retains the generated `workstation.tfplan` file. It must be excluded from Git version control.
- Stop the workstation when not required to minimize AWS compute charges. EBS storage charges may continue.

### 15. Implementation Status

- Centralized environment configuration: Completed
- Shell script development: Completed
- Manual approval removal: Completed
- Windows AWS CLI output compatibility: Implemented
- Logging configuration: Completed
- Error handling: Completed
- Backend verification logic: Implemented
- VPC remote state verification logic: Implemented
- EC2 key pair verification logic: Implemented
- Terraform initialization logic: Implemented
- Terraform formatting check: Implemented
- Terraform validation logic: Implemented
- Terraform plan and apply automation: Implemented
- Bash syntax validation: Pending confirmation
- Updated automation script execution: Pending
- Workstation software verification: Pending
- Fresh AWS account testing: Pending

**Status: Automation script prepared. End-to-end execution and verification pending.**

--- 