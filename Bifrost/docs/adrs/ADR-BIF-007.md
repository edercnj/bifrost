---
id: ADR-BIF-007
title: RabbitMQ como Backbone de Mensageria Inter-Componentes
status: Accepted
decision-date: 2026-01-15
context-date: 2025-11-27
authors:
  - Bifrost Architecture Team
related-adrs:
  - ADR-BIFROST-001
  - ADR-BIFROST-002
  - ADR-BIFROST-003
  - ADR-MDM-003
  - ADR-DATA-001
impacts:
  - Yggdrasil
  - Vanir
  - Sindri
  - Heimdall
  - Huginn (indiretamente)
---

# ADR-BIF-007 — RabbitMQ como Backbone de Mensageria Inter-Componentes

## 1. Contexto

### 1.1 Problema a Resolver

A plataforma Bifrost é composta por **11 componentes independentes** (Huginn, Yggdrasil, Vanir, Sindri, Heimdall, Svalinn, Mimir, Forseti, Brokkr, Muninn, Dragonfly) que precisam se comunicar de forma **assíncrona, resiliente e desacoplada**.

O padrão atual de comunicação apresenta limitações:

1. **Acoplamento Direto:** Alguns componentes realizam chamadas síncronas gRPC diretas, criando dependências temporais (ex: Vanir aguardando Sindri para validar capacidade de Stamps).

2. **Ausência de Retry Automático:** Quando um componente falha, não há mecanismo de fila para reprocessamento automático.

3. **Perda de Mensagens:** Em cenários de falha parcial, eventos críticos (ex: `MerchantCreated`, `CellUp`) podem não ser propagados para todos os consumidores.

4. **Dificuldade de Escalabilidade:** Múltiplos componentes precisam ser notificados do mesmo evento (ex: Heimdall, Catalog Services locais, Projeções de Leitura). Sem um barramento, requer N chamadas diretas.

5. **Falta de Observabilidade de Eventos:** Não há forma centralizada de rastrear eventos de negócio através do sistema.

### 1.2 Escopo de Mensageria

O barramento de mensageria deve cobrir **eventos de domínio** críticos publicados pelos componentes:

#### Eventos do Vanir (Master Data Hub)
- `pki.certificate.issued` — Certificado X.509 emitido para dispositivo
- `pki.certificate.revoked` — Certificado revogado (dispositivo suspenso)
- `masterdata.merchant.created` — Novo Merchant cadastrado
- `masterdata.merchant.updated` — Merchant atualizado (taxas, limites, status)
- `masterdata.merchant.suspended` — Merchant suspenso (fraude, compliance)
- `masterdata.merchant.terminated` — Merchant encerrado
- `masterdata.device.activated` — Terminal ou app ativado
- `masterdata.device.revoked` — Terminal ou app revogado
- `placement.rule.updated` — Regra de Placement modificada

#### Eventos do Yggdrasil (Data Platform)
- `topology.stamp.registered` — Novo Stamp registrado
- `topology.stamp.decommissioned` — Stamp removido da topologia
- `topology.shard.rebalanced` — Shards redistribuídos
- `ledger.block.sealed` — Novo bloco selado na chain

#### Eventos do Sindri (Infrastructure Provisioner)
- `infrastructure.stamp.provisioned` — Stamp físico criado e pronto
- `infrastructure.stamp.capacity.changed` — Capacidade do Stamp alterada
- `infrastructure.stamp.decommissioned` — Stamp deletado

#### Eventos do Brokkr (Kubernetes Operator)
- `cell.created` — Célula criada dentro de um Stamp
- `cell.terminated` — Célula encerrada
- `cell.rebalanced` — Tenants redistribuídos entre Células

#### Eventos do Heimdall (Discovery Service)
- `discovery.map.published` — Novo mapa de topologia publicado
- `discovery.seed.updated` — Seed node atualizado

### 1.3 Padrão de Replicação: "Oracle Injection"

Conforme descrito em ADR-MDM-003 (Vanir), o RabbitMQ é utilizado para o fluxo de replicação de dados:

1. **Oracle (Vanir) Injeta Evento:** Vanir publica `MerchantCreated` no barramento.
2. **Yggdrasil Persiste em Ledger:** O evento é registrado no Ledger Global (imutável).
3. **Catalog Services Consomem:** Cada Stamp consome o evento via RabbitMQ e materializa o Merchant localmente em cache L2 (Dragonfly).
4. **Garantia de Consistência Eventual:** P99 < 5 segundos entre publicação e replicação (conforme SLI em Vanir).

## 2. Decisão

### 2.1 Adoção de RabbitMQ 3.13.x

Optamos por **RabbitMQ 3.13.x** como o barramento de mensageria único da plataforma Bifrost, em vez de alternativas como Apache Kafka, NATS/JetStream ou serviços cloud-native (SQS/Pub/Sub).

**Justificativa de RabbitMQ sobre Kafka:**
- RabbitMQ oferece **routing flexível** (topic exchanges) sem a complexidade de tópicos Kafka.
- Suporte nativo a **dead-letter queues (DLQ)** para mensagens com falha recorrente.
- **Menor overhead operacional** em ambientes Kubernetes (não requer Zookeeper, broker mais leve).
- **Melhor adequação** a padrões de replicação ocasional e baixo throughput de eventos de catálogo.
- Kafka é mais apropriado para **stream processing** em larga escala (não é o caso aqui).

**Justificativa de RabbitMQ sobre NATS/JetStream:**
- NATS é mais simples, mas RabbitMQ oferece **persistência robusta** e **confirmação de entrega** críticas para transações financeiras.
- Maturity: RabbitMQ tem **11+ anos** de produção em ambientes críticos.
- Ecossistema: Bibliotecas cliente maduras em Go, Java, Node.js, etc.

**Justificativa de Kubernetes-only vs Cloud-Native:**
- Conforme ADR-BIFROST-003, a plataforma é **cloud-agnostic**.
- RabbitMQ roda como **StatefulSet** no Stamp-MGMT, sem dependências de SQS (AWS) ou Pub/Sub (GCP).
- Garante **portabilidade** entre provedores de nuvem e data centers on-premises.

### 2.2 Topologia de RabbitMQ

#### 2.2.1 Deployment Global (Stamp-MGMT)

RabbitMQ roda como **StatefulSet** de 3 nós no Stamp-MGMT para alta disponibilidade:

```yaml
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: rabbitmq-global
  namespace: bifrost-control-plane
spec:
  serviceName: rabbitmq-global
  replicas: 3
  selector:
    matchLabels:
      app: rabbitmq-global
  template:
    metadata:
      labels:
        app: rabbitmq-global
        app.kubernetes.io/name: rabbitmq
        app.kubernetes.io/component: messaging
        app.kubernetes.io/part-of: bifrost
    spec:
      containers:
      - name: rabbitmq
        image: rabbitmq:3.13-management-alpine
        ports:
        - containerPort: 5672
          name: amqp
        - containerPort: 15672
          name: management
        env:
        - name: RABBITMQ_ERLANG_COOKIE
          valueFrom:
            secretKeyRef:
              name: rabbitmq-secret
              key: erlang-cookie
        volumeMounts:
        - name: rabbitmq-data
          mountPath: /var/lib/rabbitmq
      securityContext:
        runAsNonRoot: true
        runAsUser: 999
        fsGroup: 999
  volumeClaimTemplates:
  - metadata:
      name: rabbitmq-data
    spec:
      accessModes: ["ReadWriteOnce"]
      storageClassName: fast-ssd
      resources:
        requests:
          storage: 50Gi
```

#### 2.2.2 RabbitMQ Regionais (por Stamp)

Cada Stamp **regional** pode ter uma instância **opcional** de RabbitMQ para integração intra-Stamp:

- Vanir, Sindri, Heimdall usam RabbitMQ Global via mTLS.
- Serviços locais (Catalog Service, Huginn) podem usar RabbitMQ Regional para eventos não-críticos.
- A replicação de Master Data sempre passa pelo RabbitMQ Global.

### 2.3 Naming Convention (Golden Template)

Seguimos rigorosamente a convenção definida em `.templates/golden-template-messaging-rabbitmq.md`:

#### Exchanges

```text
bifrost.<bounded-context>.<service>.exchange
```

Exemplos:
- `bifrost.control-plane.vanir.exchange` → Eventos publicados pelo Vanir
- `bifrost.control-plane.sindri.exchange` → Eventos publicados pelo Sindri
- `bifrost.control-plane.yggdrasil.exchange` → Eventos publicados pelo Yggdrasil
- `bifrost.discovery.heimdall.exchange` → Eventos publicados pelo Heimdall

**Tipo de Exchange:**
- **Domain Events:** `topic` exchange (roteamento por wildcard)
- **Commands:** `direct` exchange (roteamento por routing key exata)

#### Queues

```text
bifrost.<bounded-context>.<service>.<purpose>.queue
```

Exemplos:
- `bifrost.control-plane.heimdall.topology-sync.queue` → Heimdall consome eventos de topologia
- `bifrost.control-plane.catalog-service.merchant-sync.queue` → Serviço local consome eventos de Merchant
- `bifrost.control-plane.yggdrasil.placement-rules.queue` → Yggdrasil consome mudanças de regras de Placement

#### Dead-Letter Queues (DLQ)

```text
<queue>.dlq
```

Exemplos:
- `bifrost.control-plane.heimdall.topology-sync.queue.dlq`
- `bifrost.control-plane.catalog-service.merchant-sync.queue.dlq`

**Roteamento para DLQ:**
- Após **N tentativas** de reprocessamento (default: 3), mensagens falhas vão para DLQ.
- DLQ é monitorada manualmente por operadores para investigação.

### 2.4 Headers de Correlação (OBRIGATÓRIO)

Todos os produtores e consumidores DEVEM usar os headers padrão:

```javascript
{
  "x-correlation-id": "corr-abc123",        // ID da requisição original
  "x-causation-id": "evt-999",              // ID do evento que causou este
  "x-tenant-id": "tenant-br-01",            // Tenant Bifrost (multi-tenant context)
  "x-stamp-id": "sa-east-1-a",              // Identificação do Stamp/Região
  "traceparent": "00-abc123...def456-...",  // W3C Trace Context para OTEL
  "x-retry-count": "0"                      // Número de tentativas
}
```

### 2.5 Envelope de Mensagem (CloudEvents)

Todas as mensagens seguem o padrão **CloudEvents 1.0** (CNCF):

```json
{
  "specversion": "1.0",
  "type": "com.bifrost.masterdata.merchant.created.v1",
  "source": "https://bifrost.control-plane/vanir",
  "id": "evt-12345",
  "time": "2026-01-15T10:30:00Z",
  "contenttype": "application/json",
  "subject": "merchants/merchant-uuid-123",
  "datacontenttype": "application/json",
  "correlationid": "corr-abc123",
  "data": {
    "merchant_id": "uuid-123",
    "mid": "123456789012345",
    "legal_name": "Loja ABC LTDA",
    "status": "ACTIVE",
    "home_stamp": "sa-east-1-a",
    "created_at": "2026-01-15T10:30:00Z"
  }
}
```

**Benefícios do CloudEvents:**
- **Padronização:** Formato universal para eventos em infraestrutura cloud-native.
- **Correlação:** Headers built-in para tracing distribuído (OTEL).
- **Versionamento:** Suporte a `type` com versão (ex: `v1`, `v2`) para evolução de esquemas.

### 2.6 Retry e Dead-Letter Policy

#### 2.6.1 Estratégia de Retry

1. **Primeira Tentativa:** Mensagem processada pela fila principal.
2. **Falha Recorrente:** Se falha, mensagem enviada para **fila de retry** com **TTL de 5 segundos**.
3. **Reprocessamento:** Após TTL expirado, mensagem retorna à fila principal para nova tentativa.
4. **Limite de Tentativas:** Após **3 tentativas**, mensagem vai para **DLQ definitiva**.

```yaml
# Configuração de Retry Queue
x-dead-letter-exchange: "bifrost.control-plane.yggdrasil.exchange"
x-dead-letter-routing-key: "bifrost.control-plane.heimdall.topology-sync.queue"
x-message-ttl: 5000  # 5 segundos
```

#### 2.6.2 Monitoramento de DLQ

DLQs são **monitoradas manualmente** por operadores via dashboard Grafana:

- Alertas disparam se `dlq_message_count > 10` por 5 minutos.
- Operador investiga a causa (erro de schema, serviço down, lógica quebrada).
- Após fix, operador reaplica mensagens da DLQ manualmente (ou via ferramenta CLI).

### 2.7 Quorum Queues para Durabilidade

Todas as queues críticas usam **Quorum Queues** (replicação interna do RabbitMQ):

```bash
# Declaração da queue via CLI
rabbitmqctl add_queue "bifrost.control-plane.heimdall.topology-sync.queue" \
  --quorum true \
  --max-in-memory-length 100000
```

**Benefícios:**
- **Replicação Automática:** 3 réplicas (master + 2 replicas) para alta disponibilidade.
- **Consistência:** Confirmação de escrita somente quando replicado em maioria.
- **Recovery:** Se um nó cai, outro assume automaticamente.
- **RPO ≈ 0:** Perda de mensagens praticamente zero.

### 2.8 Isolamento por Stamp (Opcionalmente)

Cada Stamp **regional** pode ter sua própria instância de RabbitMQ para eventos locais:

- **RabbitMQ Global (Stamp-MGMT):** Events críticos de Master Data (Vanir, Sindri, Yggdrasil).
- **RabbitMQ Regional (por Stamp):** Eventos intra-Stamp e integração com sistemas legados.

**Isolamento Fornece:**
- Resiliência: Falha em RabbitMQ Regional não afeta replicação global.
- Conformidade: Dados sensíveis podem ser mantidos no Stamp (LGPD/GDPR).
- Performance: Eventos locais não congestiona filas globais.

## 3. Consequências

### 3.1 Positivas

1. **Desacoplamento Temporal:** Componentes não precisam estar online simultaneamente. Vanir publica evento independentemente de Heimdall estar processando.

2. **Resilência:** Falhas de componentes (ex: Heimdall down) não bloqueiam o Vanir. Eventos ficam em fila até Heimdall voltar.

3. **Observabilidade:** Todos os eventos de negócio passam por um ponto centralizado, facilitando auditoria e troubleshooting.

4. **Escalabilidade:** Novos consumidores podem ser adicionados sem modificar o produtor. Ex: Novo serviço de Analytics consome `masterdata.merchant.*`.

5. **Padrão Maduro:** RabbitMQ é produção-ready em 10k+ empresas. Stack bem documentado, bibliotecas client sólidas.

### 3.2 Negativas (Trade-Offs)

1. **Complexidade Operacional:** Adiciona um componente stateful crítico à infraestrutura (RabbitMQ Cluster).
   - Requer monitoramento, alertas, políticas de backup.
   - Equipe de SRE deve entender clustering (split-brain, quorum elections).

2. **Overhead de Network:** Todas as mensagens transitam por RabbitMQ, adicionando latência (< 10ms típica, mas perceptível em cenários de ultra-baixa-latência).

3. **Garantias Semânticas Fracas:** RabbitMQ oferece "at-most-once" ou "at-least-once", não "exactly-once" nativo.
   - Consumidores DEVEM ser idempotentes (de-duplication por `event_id`).

4. **Custo de Storage:** RabbitMQ persiste mensagens em disco. TTL de retenção deve ser configurado (recomendado: 1 dia para eventos, 7 dias para commands).

5. **Dependency Lock-In:** Escolher RabbitMQ significa investir em expertise específica. Mudança futura para Kafka/NATS exigiria refactor substancial.

### 3.3 Riscos

#### 3.3.1 Split-Brain Cluster

**Risco:** Se a partição de rede dividir o cluster RabbitMQ em 2 partições, ambas podem assumir "quórum" se mal configuradas.

**Mitigação:**
- Usar **quorum-based** leader election (Raft, não LCR).
- Configurar `cluster_partition_handling = autoheal` para resolver automaticamente.
- Monitorar métrica `rabbitmq_cluster_network_partitions` via Prometheus.

#### 3.3.2 Entrega Fora de Ordem

**Risco:** Se múltiplas instâncias de um consumidor rodam em paralelo, eventos podem ser processados fora de ordem.

**Exemplo Problemático:**
1. `MerchantCreated` event chega
2. `MerchantUpdated` event chega
3. Consumidor 1 processa Updated antes de Created

**Mitigação:**
- Consumidores críticos usam **single-threaded consumption** (1 worker por consumer group).
- Events com dependência de sequência usam `x-sequence-id` para detecção de desordenação.

#### 3.3.3 Sobrecarga de RabbitMQ

**Risco:** Se Vanir publica eventos muito rapidamente (storm) e consumidores são lentos, fila cresce indefinidamente.

**Mitigação:**
- Limitar **taxa de publicação** (rate limiting no Vanir).
- Configurar **backpressure** (bloquear publicação se fila > limiar).
- Escalar consumidores (multi-instância, mais workers).
- Monitorar `queue_messages_unacked` e alertar se > 10k.

## 4. Alternativas Consideradas

### 4.1 Apache Kafka

**Razões de Rejeição:**
- **Complexidade:** Requer Zookeeper para coordenação (versões < 4.0).
- **Throughput Desnecessário:** Bifrost precisa de ~100-1k msgs/sec, Kafka é otimizado para 100k+.
- **Semântica:** Kafka oferece apenas "at-least-once", exigindo mesmos esforços de idempotência que RabbitMQ.
- **Overhead:** Maior footprint de memória e CPU.

**Quando Kafka seria apropriado:**
- Se Bifrost precisasse fazer **stream processing** (agregações, joins em tempo real).
- Se volume de eventos fosse > 1M msg/sec.

### 4.2 NATS / JetStream

**Razões de Rejeição:**
- **Persistência Incompleta:** JetStream ainda é relativamente novo (v2.2+), menos testado em produção.
- **Maturity:** RabbitMQ tem 11+ anos de battle-testing; NATS tem 7 anos.
- **Ecossistema:** Menos bibliotecas client maduras (especialmente em Java/Quarkus).

**Quando NATS seria apropriado:**
- Bifrost se tornasse **puramente event-driven** com < 100ms latency targets.
- Se footprint de memória fosse crítico (NATS é ~10% da memória de RabbitMQ).

### 4.3 Serviços Cloud-Native (SQS/Pub+Sub)

**Razões de Rejeição:**
- **Vendor Lock-In:** Contradiz ADR-BIFROST-003 (cloud-agnostic).
- **LGPD/GDPR:** Dados de eventos podem conter PII; armazenar em serviço cloud gerenciado gera compliance complexity.
- **Operacional:** SQS tem quirks (message deduplication, visibility timeout) específicos da AWS.

**Quando cloud-native seria apropriado:**
- Bifrost fosse **single-cloud** strategy (only AWS, only GCP).
- Aplicação não tivesse requisitos de conformidade de dados.

## 5. Implementação

### 5.1 Roadmap de Adoção

#### Fase 1 (Sprint 1-2): Infraestrutura
- [ ] Deploy RabbitMQ StatefulSet no Stamp-MGMT via Helm/Kustomize.
- [ ] Configurar quorum queues e DLQs.
- [ ] Criar exchanges e bindings conforme naming convention.

#### Fase 2 (Sprint 3-4): Vanir
- [ ] Vanir publica `masterdata.merchant.{created,updated,suspended}`.
- [ ] Implementar retry/DLQ logic com `x-retry-count` header.

#### Fase 3 (Sprint 5-6): Consumidores
- [ ] Heimdall consome e publica topology maps.
- [ ] Catalog Services (por Stamp) consomem eventos e atualizam cache local.

#### Fase 4 (Sprint 7+): Extensão
- [ ] Yggdrasil, Sindri, Brokkr publisham seus eventos.
- [ ] Integração de eventos de infraestrutura no fluxo de sincronização.

### 5.2 Testing Strategy

#### Unit Tests
- Mock de produtores/consumidores usando **testcontainers-rabbitmq**.
- Validação de serialização CloudEvents.

#### Integration Tests
- RabbitMQ real em container (Testcontainers).
- Cenários: retry, DLQ, reordenação, timeout.

#### Smoke Tests
- Health check de RabbitMQ (conexão AMQP).
- Publicação/consumo de evento dummy.

## 6. Monitoramento e Observabilidade

### 6.1 Métricas Prometheus

- `rabbitmq_queue_messages_ready` — Mensagens prontas para consumo
- `rabbitmq_queue_messages_unacked` — Mensagens aguardando ACK
- `rabbitmq_channel_messages_published_total` — Total publicado
- `rabbitmq_channel_messages_confirmed_total` — Total confirmado
- `rabbitmq_queue_consumer_count` — Consumidores ativos

### 6.2 Alertas

| Alerta | Threshold | Ação |
|--------|-----------|------|
| RabbitMQ Down | N/A | Page on-call imediatamente |
| Queue Backlog | > 100k msgs | Escalar consumidores |
| DLQ Backlog | > 10 msgs | Manual investigation |
| Memory High | > 80% | Buscar leak, restart se necessário |
| Cluster Partition | true | Auto-heal ou manual recover |

### 6.3 Logs e Tracing

- RabbitMQ expõe logs via `/var/log/rabbitmq/rabbit@*.log`.
- Integração com Grafana Loki para análise de logs.
- Cada mensagem carrega `traceparent` para correlação com OTEL Traces.

## 7. Conformidade e Segurança

### 7.1 Proteção de Dados Sensíveis

RabbitMQ NÃO deve persistir:
- **PAN (Primary Account Number)** — números de cartão completos.
- **PIN Block** — dados de PIN criptografados.
- **Track Data** — dados de trilha magnética/chip.

**Mitigação:** Eventos conterão apenas **IDs/UUIDs** de entidades, nunca dados brutos. Ex:

```json
{
  "type": "com.bifrost.masterdata.merchant.created.v1",
  "data": {
    "merchant_id": "uuid-123",      // ✅ OK
    "mid": "123456789012345",        // ✅ OK (Business ID, não sensível)
    "legal_name": "Loja ABC LTDA"    // ✅ OK
  }
}
```

### 7.2 Conformidade LGPD/GDPR

- RabbitMQ roda **no Stamp-MGMT** (Brasil), respeitando residência de dados.
- TTL de retenção: **7 dias** para eventos (configurable).
- "Right to be forgotten" implementado via **soft-delete**: PII é removido do World State, mas referência (event_id) permanece no Ledger para auditoria.

### 7.3 Autenticação e Autorização

- Cada componente autentica via **mTLS** (certificado X.509 via Svalinn).
- RBAC: Vanir publica a `vanir.exchange`, Heimdall consome de `heimdall.*.queue` (permissões granulares).
- Senha padrão RabbitMQ substituída por credencial forte via Kubernetes Secret.

## 8. Referências

- **Golden Template:** `.templates/golden-template-messaging-rabbitmq.md`
- **RabbitMQ Docs:** https://www.rabbitmq.com/docs
- **CloudEvents Spec:** https://cloudevents.io
- **W3C Trace Context:** https://w3c.github.io/trace-context/
- **Bifrost Architecture:** `ARCHITECTURE-OVERVIEW.md`
- **Vanir Documentation:** `Vanir/docs/ARCHITECTURE-OVERVIEW.md`
- **Yggdrasil Documentation:** `Yggdrasil/docs/ARCHITECTURE-OVERVIEW.md`

## 9. Histórico de Aprovações

| Data | Aprovador | Status | Notas |
|------|-----------|--------|-------|
| 2026-01-15 | Architecture Team | Accepted | Aprovado para implementação em Sprint 1 |

