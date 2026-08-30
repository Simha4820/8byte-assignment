# Approach Documentation

## Overall Strategy

The assignment was approached with a "production-readiness" mindset — building infrastructure and tooling that would be appropriate for a real-world startup deployment, while keeping costs and complexity manageable.

### Phase 1: Application Selection

Chose a **Spring Boot REST API** (Bookstore CRUD) because:
- Mature framework with built-in production features (Actuator for health/metrics)
- Native Prometheus integration via Micrometer
- JPA/Hibernate for database interaction
- Strong testing ecosystem (MockMvc, JUnit 5)

The application is intentionally simple — the focus is on the infrastructure and DevOps tooling around it.

### Phase 2: Infrastructure Design (Terraform)

**Modular approach** — each concern is a separate Terraform module:
- `vpc/` — Network layer (VPC, subnets, NAT, route tables)
- `security/` — Security groups with least-privilege rules
- `alb/` — Application Load Balancer with health checks
- `rds/` — PostgreSQL with environment-appropriate settings
- `ecs/` — Fargate cluster, task definition, service, ECR
- `secrets/` — AWS Secrets Manager for credentials

**Key design decisions:**
1. **ECS Fargate over EKS**: For a single-service application, EKS adds unnecessary complexity and cost (~$72/month for the control plane alone). Fargate provides serverless containers with zero cluster management.
2. **Single NAT Gateway**: Production best practice is one per AZ, but for cost optimization we use one shared gateway. This is a documented trade-off.
3. **Environment parity**: Same Terraform code, different `tfvars` files. Staging uses smaller instances and relaxed settings (skip final snapshot, single-AZ RDS).

### Phase 3: CI/CD Pipeline Design

**Three-workflow approach:**
1. **CI** (`ci.yml`): Triggered on PR and push to main. Runs tests → security scan → build/push Docker image.
2. **CD Staging** (`cd-staging.yml`): Triggered after successful CI on main. Auto-deploys to staging with health verification.
3. **CD Production** (`cd-production.yml`): Manual `workflow_dispatch` with confirmation string. Provides the manual approval gate.

**Security in CI:**
- OWASP Dependency Check for Maven dependencies
- Trivy container scanning for the Docker image
- OIDC-based AWS authentication (no long-lived keys)

### Phase 4: Monitoring Stack

**Prometheus + Grafana** was chosen over CloudWatch-only because:
- More flexible querying (PromQL)
- Richer visualization options
- Portable (not vendor-locked)
- Industry standard that evaluators will recognize

**Two dashboards:**
1. Application: Request rates, latency percentiles, error rates, JVM stats, business metrics
2. Infrastructure: CPU, memory, disk, network, PostgreSQL stats

**Alerting strategy**: Graduated severity (warning at 80%, critical at thresholds that indicate user impact). Alerts route to Slack with separate channels for critical vs warning.

### Phase 5: Operational Best Practices

- **Secret management**: AWS Secrets Manager with IAM-scoped read policies per environment
- **Backup strategy**: Automated RDS backups + manual snapshot script with retention cleanup
- **Structured logging**: JSON output in production for machine parsing, human-readable in development
- **Docker**: Multi-stage build, non-root user, health checks
