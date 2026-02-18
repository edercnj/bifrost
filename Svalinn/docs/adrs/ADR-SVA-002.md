---
id: ADR-SVA-002
title: CRL Distribution — Unificação de Nomenclatura (Controller vs Distributor)
status: Accepted
date: 2026-02-17
author: Eder
---

# ADR-SVA-002: CRL Distribution — Unificação de Nomenclatura (Controller vs Distributor)

## Contexto

A documentação Svalinn referencia dois termos relacionados à publicação e distribuição de Listas de Revogação de Certificados (CRL): **Controller** e **Distributor**.

**Problema:** A nomenclatura é ambígua. Não está claro se:
1. São o mesmo componente com nomes diferentes?
2. São componentes distintos com responsabilidades diferentes?
3. Qual é a divisão de responsabilidades entre eles?

Esta ambiguidade causa confusão na implementação, testes e documentação.

---

## Questões Centrais

1. **Unificação vs. Separação:** Controller e Distributor devem ser um único componente ou dois?
2. **Responsabilidades:** Quem orquestra? Quem executa?
3. **Padrão Arquitetural:** Segue qual padrão? (Command Pattern, Orchestrator-Worker, etc.)
4. **Topologia de Deploy:** Rodam no mesmo Pod? Em Pods diferentes?

---

## Alternativas Consideradas

### Alternativa A: Um Único Componente Unificado (Rejected)

**Descrição:** Apenas "CRL Manager" (ou "CRL Service"), que faz tudo: orquestra, gera e publica.

```java
@ApplicationScoped
public class CrlManager {
    public void publishCrl() {
        generateCrl();      // Gera a CRL
        signCrl();          // Assina com Vault
        uploadToMinio();    // Publica em MinIO
        purgeCdnCache();    // Invalida cache CDN
    }
}
```

**Vantagens:**
- Simples, tudo em um lugar
- Fácil de testar

**Desvantagens:**
- **Violação SRP:** Uma classe faz 3 coisas (geração, assinatura, distribuição)
- **Difícil de escalar:** Se distribuição falha, retry é complexo
- **Sem rastreamento de estado:** Não há visibilidade sobre qual etapa falhou
- **Acoplamento:** Geração está acoplada à distribuição

**Decisão:** ❌ REJEITADA — Violaria Clean Code e Single Responsibility.

---

### Alternativa B: Controller como Orchestrator Síncrono (Rejected)

**Descrição:** Controller orquestra o fluxo sequencial e espera cada etapa completar.

```
Request → Controller
    ├→ 1. Gera CRL (Gerador)
    ├→ 2. Assina com Vault (Signer)
    ├→ 3. Upload MinIO (Distributor)
    └→ Retorna resultado síncrono
```

**Vantagens:**
- Fluxo visível e debugável
- Garantia de ordem

**Desvantagens:**
- **Timeouts:** Controller aguarda cada etapa; bloqueios em Vault/MinIO
- **Sem resiliência:** Se MinIO estiver lento, tudo fica lento
- **Latência SLA:** Impossível manter < 1s de latência de publicação
- **Escalabilidade:** Bloqueio síncrono não escalável

**Decisão:** ❌ REJEITADA — Síncrono não funciona para operações I/O pesadas.

---

### Alternativa C: Padrão Choreography (Event-Driven, Rejected)

**Descrição:** Cada componente reage a eventos; não há orquestrador central.

```
CrlGenerator publica "crl.generated"
    ↓
CrlSigner consome e publica "crl.signed"
    ↓
CrlDistributor consome e publica "crl.published"
    ↓
Metrics atualizam
```

**Vantagens:**
- Altamente desacoplado
- Escalável horizontalmente

**Desvantagens:**
- **Difícil de debugar:** Fluxo não é linear
- **Sem visibilidade global:** Não há ponto único que sabe se "publicação completa" sucedeu
- **Erro em cascata:** Falha em um evento afeta toda a sequência
- **Overhead:** Cada evento requer persistência em RabbitMQ/Kafka

**Decisão:** ❌ REJEITADA — Complexidade desnecessária para operação offline-friendly.

---

## Solução Selecionada: Orchestrator-Worker Pattern

**Decisão:** ✅ ACEITA

Implementar dois componentes **distintos** e **bem definidos**:

### 1. Svalinn Controller (Orchestrator)

**Localização:** `com.bifrost.svalinn.controller`
**Responsabilidade:** Coordena o ciclo de vida do Svalinn (startup, rotação, shutdown)

```java
@ApplicationScoped
public class SvalinnController {
    private final CrlDistributionService crlDistribution;
    private final VaultHealthCheck vaultHealth;
    private final ConfigurationReloader configReloader;

    @Inject
    public SvalinnController(CrlDistributionService crlDist, ...) {
        this.crlDistribution = crlDist;
        ...
    }

    // Ativado via Quarkus lifecycle
    void onApplicationStart(@Observes StartupEvent ev) {
        LOG.info("Svalinn Control Plane starting...");
        vaultHealth.checkSealed();           // Health check crítico
        crlDistribution.schedulePeriodicJob();  // Dispara worker
        configReloader.startWatching();      // Watch em ConfigMap
    }

    void onApplicationStop(@Observes ShutdownEvent ev) {
        LOG.info("Svalinn Control Plane shutting down...");
        crlDistribution.cancelScheduledJob();
        configReloader.stopWatching();
    }
}
```

**Responsabilidades:**
- Detectar estado de Vault (sealed/unsealed)
- Disparar jobs periódicos (CRL, rotação de CA)
- Monitorar mudanças em ConfigMap/Secrets
- Healthcheck do Svalinn (via `/q/health`)
- Logs de auditoria do lifecycle

**Padrão:** Orchestrator, Lifecycle Manager

---

### 2. Svalinn CRL Distributor (Worker)

**Localização:** `com.bifrost.svalinn.crl.distributor`
**Responsabilidade:** Executa a tarefa de gerar, assinar e publicar CRL (assincronamente)

```java
@ApplicationScoped
public class CrlDistributionService {
    private final CrlGenerator generator;
    private final CrlSigner signer;
    private final CrlPublisher publisher;
    private final MeterRegistry metrics;
    private ScheduledExecutorService scheduler;

    @Inject
    public CrlDistributionService(CrlGenerator gen, CrlSigner sgn, CrlPublisher pub, ...) {
        this.generator = gen;
        this.signer = sgn;
        this.publisher = pub;
        ...
    }

    // Chamado pelo Controller no startup
    public void schedulePeriodicJob() {
        scheduler = Executors.newScheduledThreadPool(1, r -> {
            Thread t = new Thread(r, "svalinn-crl-distributor");
            t.setDaemon(false);
            return t;
        });

        // Job a cada 15 minutos
        scheduler.scheduleAtFixedRate(
            this::publishCrlForAllRegions,
            1,      // delay inicial de 1 min
            15,     // período de 15 min
            TimeUnit.MINUTES
        );
    }

    public void cancelScheduledJob() {
        if (scheduler != null) {
            scheduler.shutdownNow();
        }
    }

    // Execução do job
    private void publishCrlForAllRegions() {
        LOG.info("CRL Distributor: Starting periodic job");

        for (String region : configuredRegions()) {
            try {
                publishCrlForRegion(region);
            } catch (Exception e) {
                LOG.error("CRL Distributor failed for region {}", region, e);
                metrics.counter("svalinn_crl_publish_failed", "region", region).increment();
            }
        }
    }

    private void publishCrlForRegion(String region) {
        var startTime = System.nanoTime();

        try {
            // 1. Geração
            byte[] crlBody = generator.generateForRegion(region);

            // 2. Assinatura (Vault Transit)
            byte[] signedCrl = signer.signWithRegionalCa(region, crlBody);

            // 3. Publicação (MinIO)
            publisher.uploadToOrigin(region, signedCrl);

            // Métricas
            long durationMs = (System.nanoTime() - startTime) / 1_000_000;
            metrics.timer("svalinn_crl_publish_duration_ms", "region", region).record(durationMs, TimeUnit.MILLISECONDS);
            metrics.counter("svalinn_crl_publish_success", "region", region).increment();

            LOG.info("CRL published successfully for region: {}", region);

        } catch (VaultException e) {
            LOG.error("Vault error during CRL signing", e);
            metrics.counter("svalinn_crl_vault_error", "region", region).increment();
            throw e;
        } catch (MinioException e) {
            LOG.error("MinIO error during CRL upload", e);
            metrics.counter("svalinn_crl_minio_error", "region", region).increment();
            throw e;
        }
    }
}
```

**Responsabilidades:**
- Geração de CRL (a partir de Vault)
- Assinatura com CA Intermediária Regional
- Upload para MinIO Origin
- Observabilidade (métricas, logs)
- Retry logic (via Quarkus Fault Tolerance)
- Scheduling (via ScheduledExecutorService)

**Padrão:** Worker, Background Job

---

## Arquitetura Resultante

```
┌─────────────────────────────────────────────────────┐
│         Svalinn Control Plane (Stamp-MGMT)          │
│                                                     │
│  ┌───────────────────────────────────────────────┐  │
│  │  Svalinn Controller                           │  │
│  │  (Orchestrator)                               │  │
│  │                                               │  │
│  │  • Lifecycle Management (startup/shutdown)   │  │
│  │  • Health Checks (Vault sealed/unsealed)     │  │
│  │  • Config Reload (watch ConfigMap)           │  │
│  │  • Dispatch CRL Job → Distributor            │  │
│  │  • Audit Logging                             │  │
│  └───────────────────────────────────────────────┘  │
│         │                                           │
│         │ schedulePeriodicJob()                     │
│         ↓                                           │
│  ┌───────────────────────────────────────────────┐  │
│  │  Svalinn CRL Distributor (Worker)             │  │
│  │                                               │  │
│  │  • Generate CRL (Vault)                       │  │
│  │  • Sign CRL (Vault Transit)                   │  │
│  │  • Publish to MinIO (S3)                      │  │
│  │  • Metrics & Observability                    │  │
│  │  • Retry Logic                                │  │
│  └───────────────────────────────────────────────┘  │
│         │     │     │                               │
│         ↓     ↓     ↓                               │
│    ┌────────┬────────┬─────────┐                   │
│    │        │        │         │                   │
│   Vault  Vault   MinIO    Metrics                  │
│  (Read) (Sign)   (Write)  (Emit)                   │
│                                                     │
└─────────────────────────────────────────────────────┘
```

---

## Exemplos de Fluxo

### Cenário 1: Startup Normal

```
1. @Observes StartupEvent
2. SvalinnController.onApplicationStart()
3. → vaultHealth.checkSealed()  [se sealed, retorna erro]
4. → crlDistribution.schedulePeriodicJob()
5. Scheduler inicia thread worker em background
6. Job roda a cada 15 minutos
```

### Cenário 2: CRL Publication Scheduled

```
1. Scheduler dispara worker thread
2. CrlDistributionService.publishCrlForAllRegions()
3. → Para cada região:
     a) generator.generateForRegion("br-sa-east")
     b) signer.signWithRegionalCa("br-sa-east", crlBody)
     c) publisher.uploadToOrigin("br-sa-east", signedCrl)
     d) metrics.record()
4. Job completa
5. Próxima execução em 15 min
```

### Cenário 3: Falha em Vault

```
1. Worker tenta assinar CRL
2. VaultException → caught
3. Métricas incrementam "svalinn_crl_vault_error"
4. Log em ERROR
5. Exception não-bloqueante (job continua outras regiões)
6. Alert dispara (métrica monitorada)
7. Retry automático em próxima execução (15 min)
```

---

## Benefícios da Decisão

✅ **Separação de Responsabilidades:**
- Controller: Orquestração e lifecycle
- Distributor: Execução e distribuição

✅ **Escalabilidade:**
- Job worker pode rodar em thread separada, sem bloquear lifecycle

✅ **Resiliência:**
- Falha em uma região não afeta outras
- Retry automático sem intervenção

✅ **Observabilidade:**
- Cada componente emite suas próprias métricas
- Traces distribuído separado para orquestração vs. execução

✅ **Testabilidade:**
- Controller pode ser testado sem Vault/MinIO (mock)
- Distributor pode ser testado isoladamente

---

## Implementação

### Estrutura de Packages

```
com.bifrost.svalinn
├── controller
│   ├── SvalinnController.java          // Main orchestrator
│   ├── HealthCheckService.java
│   └── ConfigurationReloadService.java
├── crl
│   ├── distributor
│   │   ├── CrlDistributionService.java // Main worker
│   │   ├── CrlGenerator.java
│   │   ├── CrlSigner.java
│   │   ├── CrlPublisher.java
│   │   └── CrlMetrics.java
│   ├── model
│   │   ├── CrlPublicationResult.java
│   │   └── RegionalCrlConfig.java
│   └── exception
│       ├── CrlGenerationException.java
│       ├── CrlSigningException.java
│       └── CrlPublicationException.java
└── port
    ├── outbound
    │   ├── VaultPort.java
    │   └── MinioPort.java
```

### Configuração

```properties
# application.properties
svalinn.crl.scheduler.enabled=true
svalinn.crl.scheduler.period-minutes=15
svalinn.crl.scheduler.initial-delay-seconds=60
svalinn.crl.regions=br-sa-east,us-east-1,eu-west-1
svalinn.crl.minio.bucket=svalinn-global-crl
```

---

## Referências

- ARCHITECTURE-OVERVIEW.md (Seção 3: Componentes e Tecnologias)
- svalinn-crl-distributor.md (Responsabilidades e Fluxo)
- Clean Code (Cap. 10: Organização de Classes)
- Single Responsibility Principle (SOLID)
