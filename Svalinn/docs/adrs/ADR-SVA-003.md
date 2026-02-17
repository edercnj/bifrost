---
id: ADR-SVA-003
title: OPA como Policy Engine — Modo de Falha e Deployment
status: Accepted
date: 2026-02-17
author: Eder
---

# ADR-SVA-003: OPA como Policy Engine — Modo de Falha e Deployment

## Contexto

A documentação Svalinn menciona **OPA (Open Policy Agent)** como motor de políticas para autorização, mas deixa vários aspectos indefinidos:

1. **Fail Mode:** O que acontece quando OPA está indisponível?
   - Permite tudo (fail-open)?
   - Nega tudo (fail-closed)?

2. **Topologia de Deploy:** OPA roda onde?
   - Como sidecar no Pod Huginn (acoplado)?
   - Centralizado em um serviço global?

3. **Sincronização de Políticas:** Como as regras Rego chegam ao OPA?
   - Bundle estático?
   - Hot-reload?

4. **Performance:** Qual é o SLA de latência de decisão OPA?

Esta ADR define essas escolhas de forma explícita.

---

## Questões Centrais

1. **Fail Mode:** Fail-open ou fail-closed em caso de OPA indisponível?
2. **Topologia:** Sidecar (per-Cell) vs. Centralizado (Global)?
3. **Bundle Management:** Como distribui políticas (Rego) para OPA?
4. **Performance SLA:** Latência máxima de decisão tolerada?
5. **Observabilidade:** Quais métricas monitorar?

---

## Alternativas Consideradas

### Alternativa A: OPA Centralizado + Fail-Open (Rejected)

**Descrição:** Um único OPA global; em caso de falha, autoriza por padrão.

```
┌─────────────┐
│  OPA Global │
└──────┬──────┘
       │
  ┌────┴────────┬─────────────┬──────────────┐
  ↓             ↓             ↓              ↓
Pod-Huginn   Pod-Huginn   Pod-Huginn   Pod-Huginn
(Check via   (Check via   (Check via   (Check via
 gRPC)        gRPC)        gRPC)        gRPC)
```

**Vantagens:**
- Uma única fonte de verdade de políticas
- Fácil de atualizar politicas globalmente

**Desvantagens:**
- **CRÍTICO: Segurança:** Fail-open (autoriza em falha) é **inaceitável** em sistema financeiro
  - Se OPA cai, tudo é autorizado (comprometimento total)
  - Viola "Fail Secure" (princípio fundamental de segurança)
- **Latência:** Cada requisição vai para serviço central (network hop, P99 latência alta)
- **Disponibilidade:** OPA centralizado = single point of failure
- **Escalabilidade:** Todas as autoridades consultam único OPA (bottleneck)

**Decisão:** ❌ REJEITADA — Fail-open é inaceitável; latência centralizada não é viável.

---

### Alternativa B: OPA Centralizado + Fail-Closed (Rejected)

**Descrição:** Um único OPA global; em caso de falha, nega por padrão.

```
Mesma topologia centralizada acima, mas com deny-on-failure.
```

**Vantagens:**
- Segurança melhorada (fail-closed)
- Fonte única de políticas

**Desvantagens:**
- **Resiliência Ruim:** OPA cai = zero transações aprovadas (outage total)
- **Latência:** P99 latência de > 1s (network hop + processing)
- **Regional Dependence:** Zona US cai, Brasil inteiro perde autorização
- **Operacional:** Um SLA global impossível manter em múltiplas regiões

**Decisão:** ❌ REJEITADA — Resiliência inaceitável (outage de OPA = outage de Huginn).

---

### Alternativa C: OPA como Sidecar + Fail-Closed (Selected)

**Descrição:** Cada Pod Huginn tem seu próprio sidecar OPA; em falha, nega.

```
┌──────────────────────────┐
│  Pod Huginn              │
│  ├─────────────────────┐ │
│  │ Huginn (App)        │ │
│  │   (Check policies)  │ │
│  └─────────┬───────────┘ │
│            │ gRPC        │
│            ↓             │
│  ┌─────────────────────┐ │
│  │ OPA Sidecar         │ │
│  │ (Bundle: Rego)      │ │
│  │ (Refresh: 30s)      │ │
│  └─────────────────────┘ │
└──────────────────────────┘
     │ (Polling)
     ↓
 MinIO Global
 (Policy Bundle)
```

**Vantagens:**
- **Segurança:** Fail-closed (nega em falha OPA local)
- **Latência:** Localhost (< 1ms), sem network hops
- **Resiliência:** Cada Cell independente; falha de um OPA não afeta outros
- **Escalabilidade:** Múltiplos OPAs em paralelo (um por Pod)
- **Graceful Degradation:** Se MinIO (policy source) indisponível, OPA funciona com último bundle conhecido

**Desvantagens:**
- **Overhead:** Múltiplas instâncias OPA (1 por Pod Huginn)
- **Sincronização:** Políticas são eventually-consistent (latência de propagação)
- **Storage:** Cada OPA copia bundle (replicação de dados)

**Decisão:** ✅ ACEITA — Melhor equilíbrio entre segurança, latência e resiliência.

---

## Solução Selecionada: OPA Sidecar com Fail-Closed

**Decisão:** ✅ ACEITA

### 1. Topologia de Deploy

**Estrutura do Pod Huginn:**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: huginn-pod
spec:
  containers:
  - name: huginn
    image: bifrost/huginn:latest
    env:
    - name: OPA_ENDPOINT
      value: "http://localhost:8181"
    ports:
    - containerPort: 8080   # REST API
    - containerPort: 8081   # gRPC

  - name: svalinn-opa        # Sidecar container
    image: openpolicyagent/opa:0.68.0
    ports:
    - containerPort: 8181   # OPA HTTP
    volumeMounts:
    - name: opa-config
      mountPath: /etc/opa
    - name: opa-bundle
      mountPath: /data/bundle
    args:
    - "run"
    - "--server"
    - "--addr=0.0.0.0:8181"
    - "--bundle"
    - "/data/bundle/bundle.tar.gz"
    - "--set=services.bundler.url=https://minio.global:9000/svalinn-bundles"
    - "--set=services.bundler.polling.min_delay_seconds=30"
    - "--set=services.bundler.polling.max_delay_seconds=30"

  volumes:
  - name: opa-config
    configMap:
      name: opa-config
  - name: opa-bundle
    emptyDir: {}
```

**Características:**
- **Sidecar:** Compartilha ciclo de vida com Huginn (co-scheduled em K8s)
- **Bundle Polling:** Atualiza a cada 30 segundos
- **Local Endpoint:** `http://localhost:8181` (latência < 1ms)
- **Graceful Degradation:** Se bundle não atualiza, usa última versão válida

### 2. Fail Mode: Fail-Closed

**Definição:**

```java
@ApplicationScoped
public class OpaAuthorizationService {
    private final OpaClient opaClient;
    private final Logger LOG = LoggerFactory.getLogger(OpaAuthorizationService.class);

    @Inject
    public OpaAuthorizationService(OpaClient client) {
        this.opaClient = client;
    }

    /**
     * Autoriza uma requisição consultando OPA.
     * Em caso de falha do OPA, NEGA por padrão (fail-closed).
     */
    public AuthorizationResult authorize(AuthorizationRequest request) {
        try {
            // Consulta OPA via gRPC (localhost, < 1ms)
            var response = opaClient.checkPermission(request);

            LOG.info("OPA decision: {} for request {}",
                response.allow() ? "ALLOW" : "DENY",
                request.transactionId());

            return new AuthorizationResult(
                response.allow(),
                response.reason(),
                "opa",
                response.policyVersion()
            );

        } catch (OpaUnavailableException e) {
            // FAIL-CLOSED: OPA não disponível = nega transação
            LOG.error("OPA sidecar unavailable, denying transaction (fail-closed)", e);
            return AuthorizationResult.denied(
                "POLICY_ENGINE_UNAVAILABLE",
                "opa-sidecar-offline"
            );

        } catch (OpaTimeoutException e) {
            // FAIL-CLOSED: Timeout = nega (não espera indefinidamente)
            LOG.error("OPA decision timeout, denying transaction (fail-closed)", e);
            return AuthorizationResult.denied(
                "POLICY_ENGINE_TIMEOUT",
                "opa-decision-timeout"
            );

        } catch (Exception e) {
            // Qualquer outra exceção = nega
            LOG.error("Unexpected error in authorization, denying transaction", e);
            return AuthorizationResult.denied(
                "AUTHORIZATION_SERVICE_ERROR",
                "unexpected-error"
            );
        }
    }
}
```

**Timeout Configuration:**

```properties
# application.properties
svalinn.opa.endpoint=http://localhost:8181
svalinn.opa.decision-timeout-ms=100      # P99 latência esperada: 1-5ms
svalinn.opa.connection-timeout-ms=1000
svalinn.opa.max-retries=0                # Sem retry (fail-fast)
```

### 3. Bundle Management (Policy Synchronization)

**Fluxo:**

```
┌──────────────────────┐
│ Svalinn Controller   │
│ (Stamp-MGMT)         │
└──────────┬───────────┘
           │
           │ 1. Atualiza políticas Rego
           │    (commit no Git)
           ↓
┌──────────────────────┐
│ CI/CD Pipeline       │
│ (Build bundle)       │
└──────────┬───────────┘
           │
           │ 2. svalinn-bundle-builder
           │    ├─ Compila Rego → bundle.tar.gz
           │    ├─ Assina com Svalinn Core
           │    └─ Upload para MinIO
           ↓
┌──────────────────────┐
│ MinIO Global         │
│ /svalinn-bundles/    │
│ ├─ bundle.tar.gz     │
│ └─ bundle.json       │
│    (versão + sig)    │
└──────────┬───────────┘
           │
           │ 3. OPA Sidecar (Polling 30s)
           │    ├─ Detect nova versão
           │    ├─ Download bundle
           │    ├─ Verify signature
           │    └─ Hot-reload Rego
           ↓
┌──────────────────────┐
│ OPA Sidecar (Pod)    │
│ /data/bundle/        │
│ ├─ bundle.tar.gz     │
│ └─ Policies loaded   │
└──────────────────────┘
```

**Conteúdo do Bundle:**

```
bundle.tar.gz
├── .manifest
│   ├── version: "v3.2.1"
│   ├── signature: "sha256:abc123..."
│   └── policy_timestamp: "2026-02-17T10:00:00Z"
└── bundle
    └── bifrost
        ├── authz
        │   ├── payment.rego       # Regras de pagamento
        │   ├── workload.rego      # Regras de identidade
        │   └── rateLimit.rego     # Regras de rate limit
        ├── data
        │   ├── merchants.json     # Dados de merchants (eventual)
        │   └── cells.json         # Dados de cells
        └── lib
            └── common.rego        # Funções compartilhadas
```

**Conteúdo: policies/bifrost/authz/payment.rego**

```rego
package bifrost.authz.payment

import future.keywords.if

default allow = false
default reason = "DENIED_BY_DEFAULT"

allow if {
    input.method == "POST"
    input.path == ["v1", "payments"]
    merchant_is_active
    device_is_authorized
    transaction_within_limits
    not system_maintenance_active
}

reason = "MERCHANT_SUSPENDED" if not merchant_is_active

merchant_is_active if {
    data.merchants[input.merchant_id].status == "ACTIVE"
}

device_is_authorized if {
    not data.revoked_devices[input.device_id]
}

transaction_within_limits if {
    limit := data.merchants[input.merchant_id].limits.max_per_tx
    input.amount <= limit
}

system_maintenance_active if {
    data.cells[input.cell_id].maintenance_mode == true
}
```

### 4. Interface de Decisão (OPA Decision Contract)

**gRPC Service (Quarkus + Quarkus gRPC):**

```proto
syntax = "proto3";
package bifrost.security.svalinn.v1;

service PolicyService {
  rpc CheckPermission(CheckPermissionRequest) returns (CheckPermissionResponse);
}

message CheckPermissionRequest {
  string policy_path = 1;          // Ex: "bifrost.authz.payment"
  string method = 2;              // Ex: "POST"
  repeated string path = 3;       // Ex: ["v1", "payments"]
  string merchant_id = 4;
  string device_id = 5;
  double amount = 6;
  string cell_id = 7;
  int32 transaction_count_today = 8;
}

message CheckPermissionResponse {
  bool allow = 1;
  string reason = 2;              // Ex: "MERCHANT_SUSPENDED"
  string policy_version = 3;      // Ex: "v3.2.1"
  int64 decision_latency_ms = 4;
}
```

**Client Java:**

```java
@ApplicationScoped
public class OpaClient {
    private final PolicyServiceGrpc.PolicyServiceBlockingStub stub;
    private final Meter meter;

    @Inject
    public OpaClient(PolicyServiceGrpc.PolicyServiceBlockingStub stub, Meter meter) {
        this.stub = stub;
        this.meter = meter;
    }

    public OpaDecision checkPermission(AuthorizationRequest request) {
        var startTime = System.nanoTime();

        try {
            var grpcRequest = CheckPermissionRequest.newBuilder()
                .setPolicyPath("bifrost.authz.payment")
                .setMethod("POST")
                .addAllPath(List.of("v1", "payments"))
                .setMerchantId(request.merchantId())
                .setDeviceId(request.deviceId())
                .setAmount(request.amount())
                .setCellId(request.cellId())
                .setTransactionCountToday(request.transactionCountToday())
                .build();

            var response = stub.checkPermission(grpcRequest);

            // Métricas
            long latencyMs = (System.nanoTime() - startTime) / 1_000_000;
            meter.timer("opa_decision_latency_ms")
                .record(latencyMs, TimeUnit.MILLISECONDS);

            if (!response.allow()) {
                meter.counter("opa_decision_deny_total",
                    "reason", response.reason()).increment();
            }

            return new OpaDecision(
                response.allow(),
                response.reason(),
                response.policyVersion(),
                latencyMs
            );

        } catch (StatusRuntimeException e) {
            if (e.getStatus().getCode() == Status.Code.UNAVAILABLE) {
                throw new OpaUnavailableException("OPA sidecar not responding", e);
            }
            if (e.getStatus().getCode() == Status.Code.DEADLINE_EXCEEDED) {
                throw new OpaTimeoutException("OPA decision timeout", e);
            }
            throw e;
        }
    }
}
```

---

## 5. Performance SLA e Observabilidade

### Performance Targets

| Métrica | Target | Justificativa |
|---------|--------|---------------|
| P50 latência | < 2ms | Localhost gRPC |
| P95 latência | < 5ms | Normal operation |
| P99 latência | < 20ms | Occasional spike |
| Throughput | > 10k RPS per Pod | 1000 TPS Huginn * 10 Pods |
| Bundle update propagation | < 1 min | Sidecar refresh 30s + OPA reload |
| Availability | > 99.99% | Local process, não falha indiscriminadamente |

### Métricas Obrigatórias

```yaml
# Prometheus scrape
metrics:
  - opa_decision_latency_ms
    type: histogram
    labels: [policy_path, decision]

  - opa_decision_total
    type: counter
    labels: [policy_path, allow]

  - opa_bundle_age_seconds
    type: gauge
    description: "Tempo desde última atualização bem-sucedida"

  - opa_bundle_errors_total
    type: counter
    labels: [reason]

  - opa_decision_deny_rate
    type: gauge
    description: "Taxa de negações (alertar se > 15%)"
```

### Alertas Críticos

| Alerta | Condição | Ação |
|--------|----------|------|
| `OpaLatencyHigh` | P99 > 100ms | Investigar Huginn load |
| `OpaBundleStale` | age > 600s | Verificar MinIO/network |
| `OpaDenyRateAnomalous` | deny_rate > 15% | Potencial ataque de auditoria |
| `OpaUnavailable` | Erros consecutivos > 10 | Pod restart (K8s lida) |

---

## 6. Exemplos de Fluxo

### Cenário 1: Transação Autorizada

```
1. Huginn recebe POST /v1/payments
2. → OpaAuthorizationService.authorize(request)
3. → OpaClient.checkPermission(grpcRequest)
4. → OPA Sidecar (localhost:8181)
5. → Executa policy "bifrost.authz.payment"
6. → merchant_is_active: TRUE
7. → device_is_authorized: TRUE
8. → transaction_within_limits: TRUE
9. → system_maintenance_active: FALSE
10. → OPA retorna allow=true, reason="ok"
11. ← Huginn processa transação
```

**Latência:** ~ 2-5ms (P95)

### Cenário 2: OPA Sidecar Falha

```
1. Huginn recebe transação
2. → OpaAuthorizationService.authorize(request)
3. → OpaClient.checkPermission(grpcRequest)
4. → Timeout (1s esperando OPA)
5. → OpaTimeoutException capturada
6. → LOG.error("OPA decision timeout, denying transaction")
7. → AuthorizationResult.denied("POLICY_ENGINE_TIMEOUT")
8. ← Huginn NEGA a transação
9. → Métrica: opa_decision_deny_total{reason="timeout"}
10. → Alert dispara: OpaUnavailable
```

**Resultado:** Transação seguramente negada (fail-closed)

### Cenário 3: Bundle Policy Update

```
1. Engenheiro faz commit de policies/bifrost/authz/payment.rego
2. → CI/CD dispara svalinn-bundle-builder
3. → Compila Rego, cria bundle.tar.gz
4. → Assina com Svalinn Core
5. → Upload para MinIO Global
6. → OPA Sidecar detecta (polling 30s)
7. → Download bundle.tar.gz
8. → Verify signature
9. → Hot-reload policies
10. → Métrica: opa_bundle_age_seconds = 0
11. → Próxima transação usa nova política
```

**Propagation Time:** < 1 min (30s poll + load)

---

## Benefícios da Decisão

✅ **Segurança:**
- Fail-closed (nega em falha, não autoriza)
- Assinatura de bundle (integridade de políticas)

✅ **Latência:**
- Localhost (< 1ms network latency)
- P99 < 20ms (aceitável para transações)

✅ **Resiliência:**
- Per-Cell independence
- Graceful degradation (último bundle válido)

✅ **Observabilidade:**
- Métricas RED (Request, Errors, Duration)
- Bundle version tracking
- Deny rate anomaly detection

✅ **Operacional:**
- Hot-reload (sem downtime de Cell)
- Escalável (um OPA por Pod)

---

## Configuração Completa

```properties
# application.properties
quarkus.grpc.clients.opa.host=localhost
quarkus.grpc.clients.opa.port=8181
quarkus.grpc.clients.opa.use-plain-text=true

svalinn.opa.decision-timeout-ms=100
svalinn.opa.connection-timeout-ms=1000
svalinn.opa.max-retries=0

# Observability
quarkus.otel.enabled=true
quarkus.micrometer.enabled=true
```

---

## Referências

- svalinn-opa.md (Policy Language & Contracts)
- ARCHITECTURE-OVERVIEW.md (Fail-Secure Principle)
- OPA Documentation: https://www.openpolicyagent.org/
- Rego Language: https://www.openpolicyagent.org/docs/latest/policy-language/
- Clean Code (Cap. 7: Error Handling, Fail Secure)
