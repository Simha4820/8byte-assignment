# Challenges Faced and Resolutions

## 1. ECS Fargate vs EKS Decision

**Challenge**: The assignment mentions "EC2 instances or ECS/EKS for application hosting." Choosing between ECS and EKS has significant implications for complexity and cost.

**Resolution**: Selected ECS Fargate because:
- Single-service application doesn't justify Kubernetes overhead
- Fargate eliminates EC2 instance management entirely
- EKS control plane costs ~$72/month regardless of workload
- The assignment values practical decision-making — ECS is the pragmatic choice here

**What EKS would add**: Service mesh, more granular networking, multi-service orchestration — not needed for this scope.

## 2. Terraform State Management

**Challenge**: Terraform state needs to be shared across team members and CI/CD pipelines without conflicts.

**Resolution**: S3 backend with DynamoDB locking:
- S3 bucket with versioning and encryption for state storage
- DynamoDB table for state locking to prevent concurrent modifications
- Separate state keys per environment prevent staging changes from affecting production

## 3. Secrets in CI/CD Pipeline

**Challenge**: Database passwords and AWS credentials must be available in pipelines without being exposed in code.

**Resolution**: Multi-layered approach:
- GitHub Secrets for CI/CD variables (AWS role ARN, ECR repository)
- AWS OIDC federation (no long-lived AWS access keys)
- AWS Secrets Manager for runtime application secrets
- Terraform `sensitive = true` markers prevent password leakage in plan output

## 4. Health Check Timing During Deployment

**Challenge**: Spring Boot applications take 15-30 seconds to start. ECS deployment health checks can falsely report failure during this window.

**Resolution**:
- Container health check includes `startPeriod: 60` to give the JVM time to warm up
- ALB target group health checks allow 3 consecutive failures before deregistering
- CD pipeline includes a retry loop (10 attempts, 15s intervals) for post-deployment verification

## 5. Monitoring Without Running Infrastructure

**Challenge**: The monitoring stack needs to be demonstrable without actually provisioning AWS infrastructure.

**Resolution**: Created `docker-compose.monitoring.yml` that runs the entire monitoring stack locally:
- Prometheus scrapes the local app container
- Grafana auto-provisions dashboards via JSON files
- PostgreSQL exporter connects to the local database
- Node exporter provides host metrics

This allows evaluation of the dashboards and alert rules without AWS costs.

## 6. Multi-Stage Docker Build Size

**Challenge**: Java applications produce large Docker images if not optimized.

**Resolution**: Multi-stage build:
- Stage 1: Full JDK + Maven for compilation
- Stage 2: JRE-only Alpine base (~200MB vs ~500MB)
- Non-root user for security
- `.dockerignore` to exclude unnecessary files from build context

## 7. Environment Parity vs Cost

**Challenge**: Production best practices (Multi-AZ, larger instances) are expensive for staging.

**Resolution**: Same Terraform modules with different `tfvars`:
- Staging: `db.t3.micro`, single-AZ, skip final snapshot, 1 ECS task
- Production: `db.t3.small`, Multi-AZ, final snapshot enabled, 2 ECS tasks
- Conditional logic in modules (`var.environment == "production"`) for environment-specific settings

## 8. Log Aggregation Strategy

**Challenge**: Collecting application, system, and access logs from containers and sending to a centralized location.

**Resolution**:
- Application logs: JSON-structured via Logstash encoder → stdout → CloudWatch via `awslogs` driver
- Fluentd as a sidecar/agent for additional log sources (system logs, access logs)
- CloudWatch Logs with 30-day retention as the centralized store
- Loki as an alternative for Grafana-native log querying in the local stack
