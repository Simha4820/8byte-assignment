# AWS Setup & Deployment Guide

## Prerequisites

1. **AWS Account** — https://aws.amazon.com/free
2. **AWS CLI v2** — https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html
3. **Terraform** — https://developer.hashicorp.com/terraform/downloads
4. **Docker Desktop** — https://www.docker.com/products/docker-desktop/
5. **Git** — https://git-scm.com/downloads

---

## Step 1: Configure AWS CLI

After creating your AWS account, create an IAM user with programmatic access:

1. Go to **AWS Console → IAM → Users → Create User**
2. Username: `terraform-admin`
3. Attach policy: `AdministratorAccess` (for this assignment; use least-privilege in production)
4. Go to the user → **Security Credentials → Create Access Key**
5. Choose "Command Line Interface (CLI)" and download the key

Then configure the CLI:

```bash
aws configure
# AWS Access Key ID: <paste your access key>
# AWS Secret Access Key: <paste your secret key>
# Default region: ap-south-1
# Default output format: json
```

Verify it works:

```bash
aws sts get-caller-identity
```

---

## Step 2: Create Terraform State Backend

Before running Terraform, create the S3 bucket and DynamoDB table for state management:

```bash
# Create S3 bucket for state
aws s3api create-bucket \
  --bucket bookstore-terraform-state-<your-unique-id> \
  --region ap-south-1 \
  --create-bucket-configuration LocationConstraint=ap-south-1

# Enable versioning
aws s3api put-bucket-versioning \
  --bucket bookstore-terraform-state-<your-unique-id> \
  --versioning-configuration Status=Enabled

# Create DynamoDB table for state locking
aws dynamodb create-table \
  --table-name terraform-state-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region ap-south-1
```

> **Important**: Replace `<your-unique-id>` with something unique (e.g., your name or a random string). S3 bucket names are globally unique.

Then update `terraform/backend.tf` with your bucket name:

```hcl
terraform {
  backend "s3" {
    bucket         = "bookstore-terraform-state-<your-unique-id>"
    key            = "infrastructure/terraform.tfstate"
    region         = "ap-south-1"
    dynamodb_table = "terraform-state-lock"
    encrypt        = true
  }
}
```

---

## Step 3: Deploy Infrastructure with Terraform

```bash
cd terraform

# Initialize Terraform (downloads providers, configures backend)
terraform init

# Preview what will be created (staging environment)
terraform plan \
  -var-file=environments/staging/terraform.tfvars \
  -var="db_username=dbadmin" \
  -var="db_password=YourSecurePassword123!"

# Apply (type 'yes' to confirm)
terraform apply \
  -var-file=environments/staging/terraform.tfvars \
  -var="db_username=dbadmin" \
  -var="db_password=YourSecurePassword123!"
```

This will create:
- VPC with 2 public + 2 private subnets
- NAT Gateway
- Application Load Balancer
- ECS Cluster (Fargate)
- RDS PostgreSQL instance
- Security Groups
- ECR Repository
- CloudWatch Log Group

**This takes ~10-15 minutes.** Note the outputs at the end — you'll need `ecr_repository_url` and `alb_dns_name`.

---

## Step 4: Build & Push Docker Image to ECR

```bash
# Get the ECR repository URL from Terraform output
ECR_URL=$(cd terraform && terraform output -raw ecr_repository_url)

# Login to ECR
aws ecr get-login-password --region ap-south-1 | \
  docker login --username AWS --password-stdin $ECR_URL

# Build the Docker image
cd app
docker build -t bookstore-app .

# Tag the image
docker tag bookstore-app:latest $ECR_URL:latest
docker tag bookstore-app:latest $ECR_URL:v1.0.0

# Push to ECR
docker push $ECR_URL:latest
docker push $ECR_URL:v1.0.0
```

---

## Step 5: Deploy to ECS

After pushing the image, update the ECS service to use it:

```bash
cd terraform

# Re-apply with the correct image tag
terraform apply \
  -var-file=environments/staging/terraform.tfvars \
  -var="db_username=dbadmin" \
  -var="db_password=YourSecurePassword123!" \
  -var="app_image_tag=v1.0.0"
```

ECS will pull the image from ECR and start the tasks.

---

## Step 6: Test the Application

Get the ALB DNS name:

```bash
cd terraform
ALB_DNS=$(terraform output -raw alb_dns_name)
echo "App URL: http://$ALB_DNS"
```

Test the endpoints:

```bash
# Health check
curl http://$ALB_DNS/actuator/health

# List books (empty initially)
curl http://$ALB_DNS/api/books

# Create a book
curl -X POST http://$ALB_DNS/api/books \
  -H "Content-Type: application/json" \
  -d '{"title":"Clean Code","author":"Robert Martin","isbn":"978-0132350884","price":29.99}'

# Get all books
curl http://$ALB_DNS/api/books

# Get a specific book
curl http://$ALB_DNS/api/books/1

# Update a book
curl -X PUT http://$ALB_DNS/api/books/1 \
  -H "Content-Type: application/json" \
  -d '{"title":"Clean Code","author":"Robert C. Martin","isbn":"978-0132350884","price":34.99}'

# Delete a book
curl -X DELETE http://$ALB_DNS/api/books/1

# Prometheus metrics
curl http://$ALB_DNS/actuator/prometheus
```

---

## Step 7: View Monitoring

### In AWS Console:

1. **ECS** → Clusters → bookstore-staging-cluster → Tasks (see running containers)
2. **CloudWatch** → Log Groups → /ecs/bookstore-staging (see application logs)
3. **RDS** → Databases → bookstore-staging-db (see database metrics)
4. **EC2** → Load Balancers → bookstore-staging-alb (see request metrics)

### Local Grafana (optional):

To demo the dashboards locally:

```bash
# From project root
docker-compose -f docker-compose.yml -f docker-compose.monitoring.yml up -d

# Open Grafana
# URL: http://localhost:3000
# Login: admin / admin
# Navigate to: Dashboards → Bookstore folder
```

---

## Step 8: Clean Up (IMPORTANT — Avoid Charges!)

When you're done testing, destroy all resources:

```bash
cd terraform

terraform destroy \
  -var-file=environments/staging/terraform.tfvars \
  -var="db_username=dbadmin" \
  -var="db_password=YourSecurePassword123!"
```

Also clean up the state backend:

```bash
# Delete the S3 bucket (must empty first)
aws s3 rm s3://bookstore-terraform-state-<your-unique-id> --recursive
aws s3api delete-bucket --bucket bookstore-terraform-state-<your-unique-id> --region ap-south-1

# Delete the DynamoDB table
aws dynamodb delete-table --table-name terraform-state-lock --region ap-south-1
```

---

## Estimated Costs (Staging)

| Resource | Free Tier? | Cost if not |
|----------|-----------|-------------|
| ECS Fargate (0.25 vCPU, 512MB) | No | ~$10/month |
| RDS db.t3.micro | Yes (12 months) | ~$15/month |
| ALB | No | ~$18/month |
| NAT Gateway | No | ~$4/day |
| ECR | 500MB free | ~$0 |
| CloudWatch | 5GB free | ~$0 |

> **NAT Gateway is the most expensive** for short tests. For a quick test, you can bring everything up, test it, and tear it down within a few hours to keep costs under $5.

---

## Troubleshooting

### ECS tasks keep failing?
```bash
# Check task logs
aws logs get-log-events \
  --log-group-name /ecs/bookstore-staging \
  --log-stream-name $(aws logs describe-log-streams \
    --log-group-name /ecs/bookstore-staging \
    --order-by LastEventTime --descending \
    --query 'logStreams[0].logStreamName' --output text) \
  --limit 50
```

### Can't connect to ALB?
```bash
# Check target group health
aws elbv2 describe-target-health \
  --target-group-arn $(cd terraform && terraform output -raw target_group_arn 2>/dev/null || echo "check console")
```

### RDS connection refused?
- Verify security group allows ECS → RDS on port 5432
- Check RDS is in `available` state: `aws rds describe-db-instances --db-instance-identifier bookstore-staging-db`
