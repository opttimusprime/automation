# RoboShop — Master Automation Execution Guide

**Environment:** dev  
**AWS Region:** us-east-1  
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

6. Verify the configuration in `config/dev.env`.

   ```bash
   TF_STATE_BUCKET="roboshop-tf-state-optimusprime"
   TF_LOCK_TABLE="roboshop-tf-lock"
   AWS_REGION="us-east-1"
   ```

7. Validate the bootstrap shell script.

   ```bash
   bash -n infrastructure/00-bootstrap.sh
   ```

8. Execute the bootstrap shell script.

   ```bash
   bash infrastructure/00-bootstrap.sh
   ```

### 2. Automated Activities — 00-bootstrap.sh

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
| AWS region | us-east-1 |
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
  --region us-east-1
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

