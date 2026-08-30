# Bookstore DevOps Assignment

End-to-end DevOps implementation for a Spring Boot Bookstore REST API, covering infrastructure provisioning, CI/CD automation, monitoring, and operational best practices.

## Architecture Overview

```
                    ┌──────────────────────────────────────────┐
                    │              AWS Cloud (ap-south-1)       │
                    │                                          │
  Internet ──────▶  │  ┌─────────┐    ┌──────────────────┐    │
                    │  │   ALB   │───▶│  ECS Fargate      │    │
                    │  │ (public)│    │  (private subnet) │    │
                    │  └─────────┘    │  ┌─────┐ ┌─────┐ │    │
                    │                 │  │Task1│ │Task2│ │    │
                    │                 │  └──┬──┘ └──┬──┘ │    │
                    │                 └────┼───────┼────┘    │
                    │                      │       │          │
                    │                 ┌────▼───────▼────┐    │
                    │                 │  RDS PostgreSQL  │    │
                    │                 │ (private subnet) │    │
                    │                 └─────────────────┘    │
                    └──────────────────────────────────────────┘
```

**Key Components:**
- **VPC**: 2 public + 2 private subnets across 2 AZs for high availability
- **ECS Fargate**: Serverless container hosting (no EC2 management overhead)
- **RDS PostgreSQL 15**: Managed database with automated backups
- **ALB**: Application Load Balancer with health-check-based routing
- **ECR**: Private container registry with image scanning

## Project Structure

```
├── app/                          # Spring Boot application
│   ├── Dockerfile                # Multi-stage build
│   ├── pom.xml                   # Maven dependencies
│   └── src/
│       ├── main/java/...         # Application source code
│       └── test/java/...         # Unit tests
├── terraform/                    # Infrastructure as Code
│   ├── main.tf                   # Module composition
│   ├── variables.tf              # Configurable parameters
│   ├── outputs.tf                # Resource outputs
│   ├── backend.tf                # S3 state management
│   ├── provider.tf               # AWS provider config
│   ├── modules/
│   │   ├── vpc/                  # Network infrastructure
│   │   ├── security/             # Security groups
│   │   ├── alb/                  # Load balancer
│   │   ├── rds/                  # PostgreSQL database
│   │   ├── ecs/                  # Container orchestration + ECR
│   │   └── secrets/              # AWS Secrets Manager
│   └── environments/
│       ├── staging/              # Staging tfvars
│       └── production/           # Production tfvars
├── .github/workflows/            # CI/CD pipelines
│   ├── ci.yml                    # Test, scan, build on PR/push
│   ├── cd-staging.yml            # Auto-deploy to staging
│   └── cd-production.yml        # Manual approval production deploy
├── monitoring/
│   ├── prometheus/               # Metrics collection + alert rules
│   ├── grafana/                  # Dashboards (app + infra)
│   ├── alertmanager/             # Alert routing
│   └── fluentd/                  # Log aggregation
├── scripts/
│   └── backup-rds.sh             # Manual RDS snapshot + cleanup
├── docker-compose.yml            # Local development
├── docker-compose.monitoring.yml # Local monitoring stack
└── README.md
```

## Prerequisites

- AWS CLI v2 configured with appropriate credentials
- Terraform >= 1.5.0
- Docker & Docker Compose
- Java 17+ and Maven 3.9+
- GitHub account (for CI/CD)

## Quick Start - Local Development

1. **Clone the repository:**
   ```bash
   git clone https://github.com/<your-username>/bookstore-devops.git
   cd bookstore-devops
   ```

2. **Start the application locally:**
   ```bash
   docker-compose up -d
   ```

3. **Verify it's running:**
   ```bash
   curl http://localhost:8080/actuator/health
   curl http://localhost:8080/api/books
   ```

4. **Start monitoring stack (optional):**
   ```bash
   docker-compose -f docker-compose.yml -f docker-compose.monitoring.yml up -d
   ```
   - Grafana: http://localhost:3000 (admin/admin)
   - Prometheus: http://localhost:9090

## Infrastructure Setup (AWS)

### 1. Configure Terraform Backend

Create the S3 bucket and DynamoDB table for state management:

```bash
aws s3api create-bucket \
  --bucket bookstore-terraform-state \
  --region ap-south-1 \
  --create-bucket-configuration LocationConstraint=ap-south-1

aws dynamodb create-table \
  --table-name terraform-state-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region ap-south-1
```

### 2. Deploy Infrastructure

```bash
cd terraform

# Initialize Terraform
terraform init

# Plan for staging
terraform plan -var-file=environments/staging/terraform.tfvars \
  -var="db_password=<secure-password>"

# Apply
terraform apply -var-file=environments/staging/terraform.tfvars \
  -var="db_password=<secure-password>"
```

### 3. Deploy to Production

```bash
terraform plan -var-file=environments/production/terraform.tfvars \
  -var="db_password=<secure-password>"

terraform apply -var-file=environments/production/terraform.tfvars \
  -var="db_password=<secure-password>"
```

## CI/CD Pipeline

### Pipeline Flow

```
PR Created ──▶ Unit Tests ──▶ Security Scan ──▶ (PR Review)
                                                     │
Merge to main ──▶ Tests ──▶ Build Image ──▶ Push to ECR
                                                     │
                                          Auto-deploy to Staging
                                                     │
                                    Manual Trigger ──▶ Deploy to Production
```

### GitHub Secrets Required

| Secret | Description |
|--------|-------------|
| `AWS_ROLE_ARN` | IAM role ARN for OIDC authentication |
| `AWS_REGION` | AWS region (e.g., `ap-south-1`) |
| `ECR_REPOSITORY` | ECR repository name |
| `SLACK_WEBHOOK_URL` | Slack webhook for notifications |

### GitHub Environments

- **staging**: Auto-deploys on merge to main
- **production**: Requires manual approval via `workflow_dispatch`

## Monitoring & Logging

### Dashboards

1. **Application Dashboard** (`bookstore-app`):
   - Request rate (req/s) by endpoint
   - Response time percentiles (p50/p95/p99)
   - Error rate with thresholds
   - JVM heap memory and threads
   - Custom business metrics (books created/deleted)
   - Database connection pool stats

2. **Infrastructure Dashboard** (`bookstore-infra`):
   - CPU usage per instance
   - Memory usage with thresholds
   - Disk usage gauge
   - Network I/O
   - PostgreSQL connections, database size, transactions/s

### Alerts

| Alert | Condition | Severity |
|-------|-----------|----------|
| HighErrorRate | >5% 5xx errors for 5 min | Critical |
| HighLatency | p99 >2s for 5 min | Warning |
| ApplicationDown | App unreachable for 1 min | Critical |
| HighCpuUsage | >80% for 10 min | Warning |
| HighMemoryUsage | >85% for 10 min | Warning |
| DiskSpaceLow | >85% usage for 5 min | Warning |
| PostgresDown | DB unreachable for 1 min | Critical |
| PostgresHighConnections | >80% pool used for 5 min | Warning |

### Centralized Logging

- **Application logs**: JSON-structured via Logstash encoder (production profile)
- **System logs**: Collected via Fluentd from syslog
- **Access logs**: ALB access logs to S3 + Fluentd collection
- **Destination**: AWS CloudWatch Logs with 30-day retention

## Architecture Decisions

| Decision | Choice | Rationale |
|----------|--------|-----------|
| Container orchestration | ECS Fargate | Serverless, no EC2 management, lower ops overhead vs EKS for simple workloads |
| Database | RDS PostgreSQL | Managed service, automated backups, Multi-AZ for production |
| CI/CD | GitHub Actions | Native GitHub integration, free for public repos, marketplace actions |
| Monitoring | Prometheus + Grafana | Industry standard, rich ecosystem, PromQL flexibility |
| Logging | Fluentd + CloudWatch | Unified log pipeline, native AWS integration, cost-effective |
| IaC | Terraform (modular) | Multi-cloud capable, strong state management, reusable modules |
| Secret management | AWS Secrets Manager | Native rotation support, fine-grained IAM policies, audit trail |

## Security Considerations

- **Network isolation**: App and DB in private subnets; only ALB exposed publicly
- **Security groups**: Least-privilege rules (ALB→ECS on app port only, ECS→RDS on 5432 only)
- **Secrets**: Database credentials stored in AWS Secrets Manager, never in code or tfvars
- **Container security**: Non-root user in Dockerfile, Trivy image scanning in CI, ECR scan-on-push
- **Dependency scanning**: OWASP Dependency Check in CI pipeline
- **Encryption**: RDS storage encrypted at rest, HTTPS via ALB (when certificate configured)
- **IAM**: Task-specific execution roles with minimal permissions
- **State security**: Terraform state encrypted in S3 with DynamoDB locking

## Cost Optimization

| Resource | Staging | Production | Optimization |
|----------|---------|------------|--------------|
| ECS Fargate | 1 task (0.25 vCPU, 512MB) | 2 tasks (0.5 vCPU, 1GB) | Right-sized per environment |
| RDS | db.t3.micro, single-AZ | db.t3.small, Multi-AZ | Multi-AZ only in production |
| NAT Gateway | 1 (shared) | 1 (shared) | Single NAT vs per-AZ to reduce cost |
| CloudWatch | 30-day retention | 30-day retention | Retention policy prevents unbounded growth |
| ECR | 10-image lifecycle | 10-image lifecycle | Auto-cleanup of old images |

**Estimated monthly cost:**
- Staging: ~$50-70/month
- Production: ~$150-200/month

**Further optimizations possible:**
- Use Fargate Spot for staging (up to 70% savings)
- Reserved capacity for production RDS
- S3 Intelligent-Tiering for logs archival

## Backup Strategy

- **RDS Automated Backups**: 1-day retention (staging), 7-day retention (production)
- **Backup Window**: 03:00-04:00 UTC daily
- **Manual Snapshots**: `scripts/backup-rds.sh` creates on-demand snapshots with configurable retention
- **Final Snapshot**: Enabled for production (prevents accidental data loss on deletion)

```bash
# Create manual backup
PROJECT_NAME=bookstore ENVIRONMENT=production ./scripts/backup-rds.sh
```

## API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/api/books` | List all books |
| GET | `/api/books/{id}` | Get book by ID |
| POST | `/api/books` | Create a book |
| PUT | `/api/books/{id}` | Update a book |
| DELETE | `/api/books/{id}` | Delete a book |
| GET | `/actuator/health` | Health check |
| GET | `/actuator/prometheus` | Prometheus metrics |
