# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**Bifrost** is a global payments-as-infrastructure platform—not a payment processor, but a platform for building resilient, low-latency payment systems. The architecture emphasizes:

- **Locality-aware geo-partitioning** with sub-200ms authorization latencies
- **Multi-region, multi-stamp design** where each Stamp is an isolated VPC + EKS cluster + YugabyteDB instance
- **Cell-based scaling** via Kubernetes Operators (Brokkr) for autonomous business unit (Cell) scaling
- **Domain-driven design** with mythologically-named services (Huginn, Muninn, Sindri, Brokkr, Yggdrasil, Svalinn, Heimdall)
- **Comprehensive observability** (OTEL, Prometheus, Thanos, Jaeger/Tempo, Grafana)
- **Stateless compute + locality-aware data**: Huginn (payment orchestrator) decoupled from Yggdrasil (sidecar proxy for data access)

**Current Branch**: `feature/US-BIF-02` (Kubernetes Stamp provisioning)

## Directory Structure

```
bifrost/
├── src/bifrost-landing/          Single-page marketing site (vanilla HTML/CSS/JS)
├── infra/terraform/
│   ├── modules/
│   │   ├── network/              Reusable VPC module (subnets, NAT, routing, security)
│   │   └── k8s_stamp/            Reusable EKS cluster module (1.29+, node groups, IRSA)
│   └── envs/dev/                 Environment composition (LocalStack-compatible)
├── tests/infra/network/          Go Terratest suite (vpc_test.go, k8s_stamp_module_test.go)
├── docs/
│   ├── architecture/             122+ markdown docs with Architecture Decision Records (ADRs)
│   │   ├── Bifrost/              Global platform docs & 22 ADRs
│   │   ├── Sindri/               Infrastructure provisioner & ADRs
│   │   ├── Huginn/               Payment orchestrator & ADRs
│   │   ├── Brokkr/               Kubernetes Operator & cell-scaling ADRs
│   │   ├── Yggdrasil/            Sidecar proxy for data localization & service map
│   │   ├── Muninn/               Data access/caching layer ADRs
│   │   ├── Svalinn/              Security & certificate management ADRs
│   │   ├── Heimdall/             Service discovery & routing ADRs
│   │   └── [other services]      Additional service documentation
│   ├── agent/commands/           Slash command prompts for Claude integration
│   ├── cyber/                    Security & compliance documentation
│   ├── stories/                  User stories & requirements
│   └── templates/                Documentation templates
├── .claude/
│   ├── agents/                   Agent specifications
│   ├── commands/                 Custom slash commands
│   └── settings.local.json       Local Claude Code configuration
├── AGENTS.md                     Repository guidelines & workflows
├── PULL_REQUEST_DRAFT.md         PR template
└── CLAUDE.md                     This file

```

## Build, Test, and Development Commands

### Terraform Modules

**Validate infrastructure code** (no provisioning):

```bash
# Validate a single module
terraform -chdir=infra/terraform/modules/network validate
terraform -chdir=infra/terraform/modules/k8s_stamp validate

# Validate entire environment
terraform -chdir=infra/terraform/envs/dev validate

# Format all Terraform files
terraform fmt -recursive infra/terraform
```

### Landing Page

**Local preview**:

```bash
cd src/bifrost-landing && python3 -m http.server 8000
# Visit http://localhost:8000
```

### Infrastructure Tests (Terratest)

**Safe validation test** (HCL syntax only, no AWS provisioning):

```bash
cd tests/infra/network
go test -run TestK8sStampModuleValidate -count=1
```

**Full integration test** (creates AWS resources, auto-cleanup with `terraform destroy`):

```bash
cd tests/infra/network
go test ./... -count=1
# Requires: AWS credentials configured, appropriate IAM permissions, cost safeguards (this provisions real resources)
```

### Code Quality

**Go tests**:

```bash
cd tests/infra/network
gofmt -w .         # Format
go test -v ./...   # Run tests with verbose output
go test -run TestName -count=1  # Single test, no caching
```

**Landing page styling**:

- No linter enforced; follow existing conventions (2-space indentation, CSS custom properties)

## Architecture Patterns

### Stamp Architecture (Infrastructure Unit)

Each Stamp is self-contained:

```
Stamp = VPC + EKS Cluster (1.29+) + YugabyteDB Instance + Monitoring Stack
  ├── Public subnets (2+ Availability Zones) → NAT Gateway, Ingress
  ├── Private subnets → EKS node groups
  ├── Node pools:
  │   ├── Stateless (Spot instances) → Huginn payment orchestrator
  │   └── Stateful (On-Demand) → YugabyteDB, Muninn cache, observability
  └── Security groups isolating control plane ↔ worker nodes
```

### Service Mesh & Sidecar Pattern

- **Yggdrasil Sidecar**: Localhost proxy handling all data access for Huginn services
- **L1 Cache**: In-memory Ristretto cache for config, high-frequency, low-volatility reads
- **Zero-Latency**: Eliminates network round-trips for local data access
- **mTLS**: All inter-service communication via mutual TLS (managed by Svalinn)

### Cell-Based Scaling (Brokkr Operator)

- **Cell (Unified Business Cell)**: Atomic unit of scale (K8s namespace + set of deployments)
- **Autonomous Scaling**: Brokkr Operator monitors load, triggers "mitosis" (cell creation) when thresholds breach
- **Reconciliation Loop**: Kubernetes Operator pattern ensuring desired state vs. actual state

### Locality-Aware Geo-Partitioning

- **Tenant Home Region**: Each merchant/tenant assigned to a "home region" (determined by data residency, payment flows)
- **Sub-200ms Latencies**: Route requests to home region to avoid intercontinental RTT penalties
- **Data Residency**: YugabyteDB geo-partitioning enforces GDPR/LGPD compliance
- **Global Ready**: Architecture prepared for multi-cloud expansion (AWS/Azure)

### Domain-Driven Design

Services are named after Norse mythology; each has a bounded context with explicit responsibilities:

- **Sindri**: Global infrastructure provisioner (Terraform, Crossplane)
- **Huginn**: Stateless payment orchestrator & core transaction logic
- **Brokkr**: Local cell operator (Kubernetes Operator for scaling)
- **Yggdrasil**: Sidecar proxy for data localization
- **Muninn**: Data access layer (caching, persistence, YugabyteDB)
- **Svalinn**: Security & certificate management (mTLS, PKI, Keycloak OIDC)
- **Heimdall**: Service discovery & routing topology

### Observability Stack

```
Applications
  ├─→ OpenTelemetry Collector
  │   ├─→ Prometheus (regional)
  │   │   └─→ Thanos (global metrics aggregation)
  │   └─→ Jaeger/Tempo (distributed tracing)
  └─→ Grafana (dashboards, alerting)
```

## Coding Standards & Conventions

### Terraform

- **Style**: `terraform fmt -recursive infra/terraform` (enforced, snake_case variables/outputs)
- **Tagging**: Tag all resources with `environment`, `bounded_context`, `service_name` for cost tracking & governance
- **Module Structure**:
  - `main.tf` → resource definitions
  - `variables.tf` → input variables with descriptions
  - `outputs.tf` → output values for downstream modules
  - `versions.tf` → provider version constraints
- **Commit messages**: `feat(infra):`, `fix(infra):`, `refactor:` with small scopes

### Go (Tests & Infrastructure Code)

- **Format**: `gofmt` before committing
- **Testing**: Table-driven tests, `t.Parallel()` where safe, assert/require from `testify`
- **Package structure**: Tests live in `*_test.go` files with appropriate build tags for AWS-dependent tests
- **Commit messages**: Conventional commits (`feat:`, `fix(scope):`, `refactor:`) with small scopes

### HTML / CSS / JavaScript (Landing Page)

- **Indentation**: 2 spaces (not tabs)
- **JavaScript**: Single quotes, no semicolons, prefer small helper functions
- **CSS**: Use custom properties (`--bg-*`, `--accent-*`) for consistency and maintainability
- **No bundler**: Vanilla assets served directly; keep dependencies minimal

## Documentation Guidelines

- **Architectural Decisions**: Document in ADRs under `docs/architecture/{SERVICE_NAME}/ADR/ADR-{SERVICE_NAME}-XX.md`
- **Service Overview**: Document service responsibilities, dependencies, and interfaces in `docs/architecture/{SERVICE_NAME}/{SERVICE_NAME}.md`
- **Service Map**: Document CRDs, databases, metrics, and external integrations in `{SERVICE_NAME}_Service_Map.md`
- **Keep ADRs up-to-date**: Reflect design decisions, trade-offs, and architectural evolution
- **Link to tickets**: Reference GitHub issues, user stories, and feature tracking in documentation

## Testing Strategy

### Infrastructure Tests

- **Validation-only tests** (`TestK8sStampModuleValidate`): Copy module to temp dir, run `terraform validate` only—safe for CI without AWS costs
- **Integration tests** (`TestK8sStampModule`, `TestNetworkModule`): Provision actual AWS resources with auto-cleanup via deferred `terraform destroy`—require AWS credentials and cost safeguards
- **Test coverage**: Test both module composition (envs/dev) and module isolation (modules/\*)

### Unit Tests (Go)

- Table-driven test patterns for multiple input/output cases
- Use `testify.assert` for non-critical assertions, `testify.require` to fail fast
- Guard tests requiring external resources with docstrings and environment checks

## Git Workflows & Conventions

### Commits

- **Format**: Conventional commits (`feat:`, `fix(scope):`, `refactor:`, `docs:`)
- **Scopes**: Small, focused (`infra`, `landing`, `tests`, `docs`)
- **Examples**:
  - `feat(infra): Add EKS Operator for cell-based scaling`
  - `fix(infra): Address security group rules for k8s_stamp module`
  - `refactor: Apply Copilot suggestions to Terraform variable naming`
  - `docs: Update Sindri architecture ADRs for multi-region setup`

### Pull Requests

- **Include**: Context, bullet-point changes, explicit test commands with results, linked GitHub issues/user stories
- **For Terraform changes**: Include `terraform plan` or `terraform validate` output
- **For landing tweaks**: Include screenshots or GIFs demonstrating visual changes
- **Template**: Use `PULL_REQUEST_DRAFT.md` as a starting point

### Feature Branches

- **Naming**: `feature/US-{TICKET_ID}-{short-description}` (e.g., `feature/US-BIF-02`)
- **Base**: Feature branches merge into `main` (production-ready baseline)
- **Lifecycle**: One feature per branch; keep isolated from unrelated work

## Security & Configuration

### Secrets & Credentials

- **Never commit**: `.terraform` directories, Terraform state files (_.tfstate, _.tfstate.backup), API keys, credentials
- **Use**: Environment variables (e.g., `TF_VAR_*` for Terraform, AWS credentials via `~/.aws/credentials`)
- **LocalStack**: For local dev testing; controlled via `enable_k8s_stamp` flag in `envs/dev/variables.tf`

### State Management

- **Remote state**: Configured in `backend.tf` (not committed to repo)
- **Local testing**: Use `terraform apply -lock=false` with caution; always verify state with `terraform show` before `destroy`

### Provider Locks

- **Commit**: `.terraform.lock.hcl` to ensure reproducible infrastructure deployments
- **Ignore**: `.terraform/`, `*.tfstate`, `*.tfstate.backup`, local plugin cache

## Common Development Tasks

### Adding a New Service Documentation

1. Create `docs/architecture/{SERVICE_NAME}/` directory
2. Add `{SERVICE_NAME}.md` with bounded context, responsibilities, and interfaces
3. Create `ADR/` subdirectory
4. Document initial architecture decision in `ADR-{SERVICE_NAME}-01.md`
5. Create `{SERVICE_NAME}_Service_Map.md` listing CRDs, databases, observability integrations

### Extending Terraform Modules

1. Add variables to `modules/{module}/variables.tf` with descriptions
2. Implement resources in `modules/{module}/main.tf`
3. Export outputs in `modules/{module}/outputs.tf`
4. Add tests in `tests/infra/network/{module}_test.go`
5. Update `infra/terraform/envs/dev/main.tf` to wire new inputs
6. Run `terraform fmt -recursive` before committing

### Modifying Infrastructure via Terraform

1. Edit `.tf` files in `infra/terraform/envs/dev/` or `infra/terraform/modules/*/`
2. Run `terraform -chdir=... plan` to review changes
3. Run validation: `terraform -chdir=... validate`
4. Run relevant tests: `cd tests/infra/network && go test -run TestName -count=1`
5. Commit with `fix(infra):` or `feat(infra):` message including plan output summary

### Running Live Infrastructure Tests

1. Ensure AWS credentials are configured: `aws sts get-caller-identity`
2. Verify target AWS account, region, and cost safeguards
3. Run: `cd tests/infra/network && go test ./... -count=1 -v`
4. **Important**: Let the deferred `terraform destroy` finish before interrupting the job; do not force-quit
5. Verify cleanup: `terraform -chdir=... show` should display empty state

## Key Dependencies & Versions

- **Go**: 1.22+
- **Terraform**: v1.9+
- **AWS Provider**: ~5.0
- **Kubernetes**: 1.29+
- **Terratest**: v0.46.1
- **testify**: v1.8.4
- **YugabyteDB**: 2.20.x (PostgreSQL-compatible)
- **OpenTelemetry**: OTEL Collector, Prometheus, Thanos, Jaeger/Tempo
- **Keycloak**: OIDC identity provider for Portal & CLI auth
- **LocalStack**: Cloud service emulation for local development

## Bifrost Services & Responsibilities

| Service        | Purpose                                        | Tech                                                 |
| -------------- | ---------------------------------------------- | ---------------------------------------------------- |
| **Sindri**     | Global infrastructure provisioner              | Terraform, Crossplane, Cluster API, Go 1.22          |
| **Huginn**     | Payment orchestrator (stateless compute core)  | Go 1.22, gRPC, ISO 8583                              |
| **Brokkr**     | Local Kubernetes Operator (cell-based scaling) | Go 1.22, Operator SDK                                |
| **Yggdrasil**  | Sidecar proxy (data localization, L1 cache)    | Ristretto, gRPC                                      |
| **Muninn**     | Data access & caching layer                    | YugabyteDB, Ristretto                                |
| **Svalinn**    | Security & certificate management              | mTLS, Keycloak, PKI                                  |
| **Heimdall**   | Service discovery & routing mesh               | Implicit topology service                            |
| **YugabyteDB** | Global distributed database                    | Multi-region geo-partitioning, PostgreSQL-compatible |

## Resources

- **Architecture Docs**: `docs/architecture/` (122+ markdown files with comprehensive ADRs)
- **Repository Guidelines**: `AGENTS.md`
- **PR Template**: `PULL_REQUEST_DRAFT.md`
- **Settings**: `.claude/settings.local.json` for Claude Code workspace configuration
- **Slash Commands**: `.claude/commands/` for custom automation
