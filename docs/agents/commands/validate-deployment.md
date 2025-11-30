# Validate Deployment - Validar Prontidão de Deployment

Valide se sua feature está pronta para deployment com todas as configurações de infraestrutura necessárias.

## Objetivo

Garantir que a feature pode ser deployada com segurança em produção com todas as dependências de infraestrutura atendidas.

## Quando Usar

- Antes de fazer merge para main/produção
- Quando feature é complex com múltiplas dependências
- Para validar Kubernetes deployment
- Antes de fazer deployment em staging/produção
- Para revisar CI/CD pipeline

## Processo de Validação

### Phase 1: Análise de Requisitos (Sequential)

- **DevOps Engineer**:
  - Revisar requisitos de infraestrutura
  - Validar dependências externas
  - Verificar variáveis de ambiente
  - Checar secrets management
  - Planejar scaling strategy

### Phase 2: Validação Técnica (Sequential)

- **DevOps Engineer**:
  - Revisar Dockerfile/containers
  - Validar Kubernetes manifests
  - Checar CI/CD pipeline
  - Validar health checks
  - Revisar resource limits

### Phase 3: Validação de Segurança (Sequential)

- **DevOps Engineer** + **Security Reviewer**:
  - Secrets não em código
  - Network policies corretas
  - SSL/TLS configurado
  - Access control correto
  - Compliance requirements

### Phase 4: Validação de Operação (Sequential)

- **DevOps Engineer**:
  - Backup strategy
  - Disaster recovery plan
  - Monitoring integrado
  - Runbooks disponíveis
  - Rollback strategy

## Entrada Esperada

### Opção 1: Feature ID

```bash
/validate-deployment PROJ-123
```

### Opção 2: Com arquivo de deployment

```bash
/validate-deployment PROJ-123 /path/to/kubernetes/deployment.yaml
```

### Opção 3: Completa

```bash
/validate-deployment
---
Feature ID: PROJ-123
Application: OAuth2 Service
Target Environment: production
Container Registry: ECR
Kubernetes: EKS
Database: RDS PostgreSQL
Message Queue: RabbitMQ
---
```

## Saída Esperada

### 1. Checklist de Validação

```
✅ Container Image
  ✓ Dockerfile exists
  ✓ Multi-stage build
  ✓ Security scan passed
  ✓ Size < 500MB

✅ Kubernetes Manifests
  ✓ Deployment defined
  ✓ Service defined
  ✓ Resources specified
  ✓ Health checks configured

✅ Configuration
  ✓ Environment variables documented
  ✓ Secrets in secrets manager
  ✓ No hardcoded credentials
  ✓ Config maps created

✅ Scaling
  ✓ HPA configured
  ✓ Min/max replicas defined
  ✓ Resource requests set
  ✓ Load testing completed
```

### 2. Deployment Readiness Report

```
DEPLOYMENT READY: ✅ YES

Status: Ready for production deployment
Confidence: 95%

Issues Found: 0
Warnings: 0
Recommendations: 0
```

### 3. Problemas Encontrados (se houver)

```
ISSUES (Blockers):
❌ Issue 1: Secrets in Dockerfile
   Severity: CRITICAL
   Fix: Use secrets manager (AWS Secrets Manager)

❌ Issue 2: No health check endpoint
   Severity: HIGH
   Fix: Implement /health endpoint

WARNINGS:
⚠️ Warning 1: High memory limit (2Gi)
   Recommendation: Consider resource optimization

⚠️ Warning 2: Single replica in production
   Recommendation: Set min replicas to 2 for HA
```

### 4. Deployment Plan

```
DEPLOYMENT PLAN

Pre-Deployment:
1. Run health checks in staging
2. Load test with expected traffic
3. Backup current production database
4. Brief on-call team

Deployment Strategy:
1. Blue-green deployment (zero downtime)
2. Health check validation
3. Smoke tests
4. Monitor for 30 minutes

Rollback Plan:
1. If errors detected, revert to blue
2. Estimated rollback time: 2 minutes
3. Data consistency verified

Post-Deployment:
1. Monitor error rates for 1 hour
2. Verify all metrics normal
3. Team notification
```

### 5. Infraestrutura Necessária

```
INFRASTRUCTURE REQUIREMENTS

Compute:
- Kubernetes cluster (EKS, GKE, or equivalent)
- Min 2 nodes for HA
- 2 CPU / 4GB memory per pod (minimum)

Storage:
- RDS PostgreSQL for user data
- Redis for caching
- S3 for file storage (if needed)

Networking:
- VPC with public/private subnets
- Security groups configured
- NAT gateway for outbound

Monitoring:
- CloudWatch or equivalent
- Prometheus for metrics
- ELK for logs
```

## Boas Práticas

✅ **FAÇA:**

- Test deployment em staging primeiro
- Use blue-green deployments
- Automated health checks
- Resource requests and limits
- Clear rollback strategy
- Monitoring desde o início
- Documented runbooks

❌ **NÃO FAÇA:**

- Deploy diretamente em produção
- Sem backup antes
- Secrets in code
- Sem health checks
- Sem resource limits
- Sem monitoring
- Sem runbooks

## Quality Gates para Deployment

```
✓ Container image built and scanned
✓ Kubernetes manifests valid
✓ Health checks functional
✓ Resource limits set
✓ Secrets in secret manager
✓ Monitoring configured
✓ Runbooks created
✓ Disaster recovery plan
✓ Scaling strategy tested
✓ Team trained
```

## Instruções para Subagentes

```
Use these subagents sequentially:
- `use subagent devops-engineer for phases 1-2 and 4`
- `use subagent security-reviewer for phase 3`

DevOps Engineer validates:
- Infrastructure requirements
- Container and Kubernetes configuration
- CI/CD pipeline
- Operational readiness

Security Reviewer validates:
- Secrets management
- Security configuration
- Compliance requirements
```

## Dicas

1. **Test primeiro**: Sempre teste em staging
2. **Backup**: Sempre backup antes de deploy
3. **Health checks**: Essencial para HA
4. **Resource limits**: Define limites explícitos
5. **Monitoring**: Configure antes do deploy
6. **Rollback plan**: Tenha sempre um plano B
7. **Documentation**: Documente tudo

## Integração com /implement-feature

Use `/validate-deployment` em Phase 5 do `/implement-feature`:

- Após code review completo
- Antes de fazer merge para main
- Garante deployment safety
- Previne problemas em produção

## Exemplo Completo

### Input

```bash
/validate-deployment PROJ-123
```

### Output (Simplified)

```
DEPLOYMENT VALIDATION REPORT

Feature: OAuth2 Authentication (PROJ-123)
Status: ✅ READY FOR PRODUCTION

Summary:
- All infrastructure requirements met
- Security checks passed
- Monitoring configured
- Health checks working
- Rollback plan documented

Deployment can proceed safely to production.

Timeline Estimate:
- Deployment duration: 5-10 minutes
- Health check validation: 2 minutes
- Post-deployment monitoring: 30 minutes
- Total: ~50 minutes

Runbook: deployment-oauth2-auth.md
Escalation: on-call-engineer@team.com
```

---

Deployment Validation Request:

$ARGUMENTS

(Forneça Feature ID e informações de deployment)
