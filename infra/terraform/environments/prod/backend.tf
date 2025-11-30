# Terraform state is configured in main.tf backend block
# This file documents the backend configuration:
#
# Backend: S3
# Bucket: bifrost-terraform-state-dev
# Key: vpc/terraform.tfstate
# Region: us-east-1
# Encryption: Enabled (AES256)
# DynamoDB Lock Table: bifrost-terraform-lock-dev
#
# Prerequisites:
# 1. Create S3 bucket: bifrost-terraform-state-dev
# 2. Enable versioning on the bucket
# 3. Enable server-side encryption (AES256)
# 4. Create DynamoDB table: bifrost-terraform-lock-dev
#    - Primary key: LockID (String)
# 5. Set up IAM role with permissions to S3 and DynamoDB
#
# To initialize backend:
# $ terraform init
#
# To migrate state from local to remote:
# $ terraform init (when backend is already configured, it will ask to migrate)
