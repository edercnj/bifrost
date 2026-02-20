---
parent: bifrost-platform
section: padroes-globais
---

# 2. Padrões e Princípios Globais

Estes padrões se aplicam a **todos** os serviços da plataforma. Cada seção de serviço referencia quais padrões globais utiliza.

## 2.1 Runtime e Protocolos

- **Runtime padrão:** Java 21 / Quarkus 3.x para serviços core. Go 1.22 apenas para K8s Operators ([Sindri](services/sindri.md), [Brokkr](services/brokkr.md)).
- **Comunicação síncrona:** REST / JSON / OpenAPI 3.0. Contratos auto-documentados via Quarkus SmallRye OpenAPI.
- **Comunicação assíncrona:** Apache Kafka 3.7.x (KRaft, sem ZooKeeper). Topics particionados por Stamp/Cell. DLQ via dead-letter topic.
- **Protocolo legado:** ISO 8583 (1987) / TCP para compatibilidade com adquirentes.

## 2.2 Persistência

- **Banco relacional:** PostgreSQL 16+ por Cell (gerenciado via CloudNativePG Operator). Cada Cell possui sua própria instância isolada.
- **Modelo de escrita:** append-only (somente INSERT). Tabela `payment_events` registra cada transação. Sem UPDATE/DELETE (RBAC no banco).
- **Centralização de dados:** Huginn publica transações diretamente no Kafka Global. Consumer no Stamp-MGMT persiste no PostgreSQL Reporting. Se Kafka indisponível, fallback para tabela `kafka_fallback` no PG Cell local (mesmo padrão do SiP: buffer local + drenagem automática).
- **Auditoria:** imutabilidade via RBAC. `idempotency_key UNIQUE` previne duplicação. `created_at TIMESTAMPTZ` para rastreabilidade.
- **Cache L1 (in-process):** Caffeine por pod Huginn. Cacheia apenas hot set (merchants/devices ativos). `max-size: 10000`, `ttl: 30s`. Custo: ~10-15MB por pod. Benefício: latência zero (~50ns vs ~500μs de rede), resiliência a falha do L2 (serve do cache local por 30s enquanto Dragonfly se recupera).
- **Cache L2 (compartilhado por Stamp):** Dragonfly v1.x (multi-threaded), 1 instância por Stamp. Cache puro LRU, `default-ttl: 3600s`. Compartilhado entre todas as Cells do Stamp. Absorve cache misses do L1, protege PostgreSQL de thundering herd. Usado por Huginn (contexto transacional) e Heimdall (mapas de topologia).
- **Justificativa L1+L2:** L1 (Caffeine) elimina network hop no hot path e dá resiliência local. L2 (Dragonfly) evita cold-start penalty e concentra dados compartilhados (topologia, BIN tables) num pool único por Stamp — sem duplicação por Cell.

## 2.3 Segurança (Zero Trust)

- **Dispositivos → Bifrost:** mTLS com certificados X.509 emitidos pelo [Svalinn](services/svalinn.md) (Device Identity).
- **Workloads → Workloads:** mTLS via SPIFFE/SPIRE + cert-manager (Workload Identity).
- **Humanos:** OIDC via Keycloak. Tokens apenas em APIs administrativas (nunca no caminho de autorização de pagamentos).

## 2.4 Observabilidade

- **Tracing:** W3C Trace Context (`traceparent`), propagado do Muninn até conectores ISO8583. OTEL Exporter + Tempo/Jaeger.
- **Logs:** JSON estruturado com correlação por `trace_id`, `merchant_id`, `device_id`, `stamp_id`. Quarkus `quarkus-logging-json`.
- **Métricas:** RED Method — Rate (TPS por Cell/Stamp/região), Errors (4xx/5xx por rota/adquirente), Duration (p50/p95/p99). Prometheus + Thanos.

## 2.5 Infraestrutura (Everything on Kubernetes)

- Todo serviço roda em Pods (Stamp-MGMT para globais, Stamps regionais para transacionais).
- Cargas stateful (PostgreSQL via CloudNativePG, Kafka, Vault) como StatefulSets com Local PV.
- Dependências de cloud encapsuladas via Operators ou Crossplane.
- Dev/CI usa LocalStack para mocks de APIs AWS.

## 2.6 Deployment Zero-Downtime

- Deployment canário + feature flags + shift gradual via Heimdall (alterando pesos de Cells no mapa de topologia).
- Versionamento de mapas (`version`, `ttl_seconds`) com rollback via API.
- Upgrades de serviços globais no Stamp-MGMT com janelas planejadas, sem impacto transacional (cache + SiP absorvem).

## 2.7 Disaster Recovery (DR)

- **Stamp-MGMT:** PostgreSQL Global com streaming replication (primary + standby síncrono). RPO ≈ 0, RTO < 15 min.
- **Stamps regionais:** podem ser recriados a partir de estado no Sindri + metadados no Vanir. Backups gerenciados pelo CloudNativePG (continuous backup). RTO dependente de provisionamento de infraestrutura (ordem de horas).
- **Dados transacionais:** publicados no Kafka Global pelo Huginn, consumidos por writer no Stamp-MGMT para PostgreSQL Reporting. RPO depende do lag do consumer (segundos em operação normal). Se Kafka indisponível, `kafka_fallback` no PG Cell local garante zero perda.

## 2.8 SLIs/SLOs Globais

| SLI                                  | SLO Target               | Observação                                    |
| :----------------------------------- | :------------------------ | :-------------------------------------------- |
| `p99_latency_authorize`              | < 200ms por região        | Caminho crítico de pagamento                  |
| `availability_transaction_path`      | ≥ 99.95% mensal           | Endpoint `/api/v1/authorize`                   |
| `kafka_consumer_lag`                 | < 5s                      | Lag do consumer Kafka → PG Reporting no Stamp-MGMT  |
| `heimdall_map_update_latency`        | < 5s após evento crítico  | `CellUp`/`HomeAssigned`                        |
| `signature_integrity`                | 99.99%                    | Nenhum mapa inválido aceito pelo SDK           |
| `sip_data_loss`                      | 0 transações perdidas     | Validado por chaos engineering                 |

## 2.9 Testing Strategy

| Nível           | O Que Testa                                                        | Ferramentas                           | Cobertura Alvo                             |
| :-------------- | :----------------------------------------------------------------- | :------------------------------------ | :----------------------------------------- |
| **Unitário**    | Lógica de domínio (regras de pagamento, state machine, validações) | JUnit 5 + Mockito + AssertJ           | ≥ 80% do domínio                           |
| **Integração**  | Serviço ↔ PostgreSQL, Dragonfly, Kafka                              | Quarkus @QuarkusTest + Testcontainers | Todos os adapters                          |
| **Contrato**    | Contratos REST entre serviços                                      | Pact (Consumer-Driven Contracts)      | Todos os pares de serviço                  |
| **E2E**         | Fluxo completo: Muninn → Ingress → Huginn → DB → resposta          | Staging + k6/Gatling                  | authorize, capture, cancel, refund         |
| **Performance** | SLAs: p99 < 200ms, TPS por Cell                                    | k6/Gatling com carga sustentada       | baseline + stress + soak                   |
| **Chaos**       | Resiliência: kill DB, kill Kafka, network partition                | Chaos Mesh (K8s native)               | SiP, failover, kafka_fallback drain       |
| **Segurança**   | mTLS, certificados, injeção, OWASP Top 10                          | OWASP ZAP + Trivy + Snyk              | Pipeline CI/CD                             |
