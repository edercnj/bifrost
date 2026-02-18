# Huginn — Architecture Overview

> **Versão:** 3.0 | **Última atualização:** Fevereiro 2026
> **Migrado de:** Huginn v1 (ARCHITECTURE-OVERVIEW.md + 3 component docs)
> **Referência global:** [PLATFORM-ARCHITECTURE.md](../../PLATFORM-ARCHITECTURE.md)

## 1. Sumário Executivo

O **Huginn** evoluiu de um simples "Orquestrador de Pagamentos" para um **Motor de Regras de Negócio (Business Rules Engine)** estateless. Na mitologia nórdica, Huginn é o "Pensamento", e nesta arquitetura, o pensamento é guiado por decisões declarativas em JSON.

Em vez de conter lógica hardcoded ou scripts complexos, o Huginn executa **Regras JSON (Routing Rules)** assinadas pelo Svalinn e armazenadas no Yggdrasil Sidecar. Isso garante que a lógica de negócio seja flexível, auditável e segura, sem os riscos de execução de código arbitrário.

O Huginn é responsável por **autorização e captura** de transações. A liquidação financeira (pagamento aos lojistas) é exclusivamente responsabilidade do **Forseti**. O Huginn mantém **túneis TCP persistentes** com adquirentes (Cielo, Rede, Stone) via conectores separados isolados (Bulkhead pattern).

## 2. Componentes e Deploy

| Componente | Tipo | Responsabilidade | Porta/Protocolo | Dependências |
|------------|------|-----------------|-----------------|--------------|
| huginn-gateway | Java Service | Ingress, mTLS, conversão de protocolo | 8080 (HTTP/2) + mTLS | Svalinn, YggdrasIL |
| huginn-core | Java Service | Business logic, roteamento, orquestração | gRPC (localhost) | Yggdrasil Sidecar |
| huginn-connector-cielo | Go Service | Adaptador Cielo, túnel TCP ISO 8583 | TCP (VPN/Direct) | huginn-core |
| huginn-connector-rede | Go Service | Adaptador Rede, túnel TCP ISO 8583 | TCP (VPN/MPLS) | huginn-core |
| huginn-connector-stone | Go Service | Adaptador Stone, túnel TCP ISO 8583 | TCP (TLS direto) | huginn-core |
| yggdrasil-sidecar | Go Sidecar | Cache L1, acesso ao banco, buffer offline (SiP) | gRPC localhost (4317) | PostgreSQL, YugabyteDB |

### 2.1 huginn-gateway

O **Gateway** atua como porteiro e tradutor. Realiza terminação mTLS com os terminais (Muninn), validação inicial de segurança e saneamento de protocolo. Converte JSON/ISO bruto para o contrato gRPC interno limpo. Utiliza a **Bifrost Root CA** (injetada via ConfigMap/Secret) para validar certificados clientes e consulta a CRL atualizada disponibilizada pelo Yggdrasil Sidecar. Por que existe: protege o Core de tráfego sujo, ataques DDoS e complexidade de rede externa.

### 2.2 huginn-core

O **Core** é a unidade de computação pura. Orquestrador stateless que executa regras de negócio, cálculos de taxas e roteamento inteligente (decide para qual adquirente enviar). Gerencia o ciclo de vida da transação (timeouts, reversals). A responsabilidade de autorização/captura é delimitada aqui; o "fechamento de lote" refere-se apenas ao envio do arquivo técnico para a adquirente, não à liquidação financeira. Sem estado local: qualquer dado necessário é injetado ou buscado no Sidecar.

### 2.3 Acquirer Connectors

Os **Conectores** (Cielo, Rede, Stone) traduzem gRPC interno para os protocolos legados ISO8583/TCP das adquirentes. Mantêm sockets persistentes e gerenciam a instabilidade externa. Funcionam como **Bulkheads**: se a Cielo cai, apenas o `huginn-connector-cielo` é afetado. Cada conector é um **Deployment separado** que se comunica com o Core via gRPC intra-cluster.

## 3. Fluxos Dinâmicos

### 3.1 Autorização com Roteamento (Happy Path)

```mermaid
sequenceDiagram
    autonumber
    participant SDK as "📱 SDK"
    participant Gateway as "🚪 Gateway"
    participant Core as "🐦 Core"
    participant Sidecar as "🧭 Sidecar"
    participant ConnCielo as "🔌 Conn Cielo"
    participant AcqCielo as "🏛️ Cielo"

    SDK->>Gateway: POST /authorize (mTLS)
    Gateway->>Core: ExecuteTransaction(gRPC)
    Core->>Sidecar: LoadRoutingRules(v2.0)
    Sidecar-->>Core: RulesJSON + Signature
    Core->>Core: VerifySignature(JSON, PubKey)
    Core->>Core: Evaluate(Transaction, Rules)
    Core-->>Core: Result: Route=Cielo
    Core->>ConnCielo: Send(ISO8583, gRPC)
    ConnCielo->>AcqCielo: TCP Send (ISO 1993)
    AcqCielo-->>ConnCielo: 00 Approved
    ConnCielo-->>Core: Response(Approved, gRPC)
    Core->>Sidecar: Commit(Transaction + Receipt)
    Sidecar-->>Core: OK (202 Accepted)
    Core-->>Gateway: 200 OK (Approved)
    Gateway-->>SDK: 200 OK
```

### 3.2 Ghost Transaction (Resposta Tardia)

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 SDK
    participant Core as 🐦 Core
    participant Conn as 🔌 Connector
    participant Acq as 🏛️ Acq

    SDK->>Core: Authorize (Deadline: 15s)
    Core->>Conn: gRPC Call
    Conn->>Acq: ISO8583 Msg

    rect rgb(255, 230, 230)
        Note right of Core: ⏱️ 15s elapsed
        Core-xConn: CANCEL
        Core-->>SDK: 504 Gateway Timeout
        Note left of SDK: Cliente vai embora
    end

    rect rgb(200, 200, 255)
        Note right of Acq: ... processamento lento (25s) ...
        Acq-->>Conn: APPROVED (Late)
        Note right of Conn: ⚠️ GHOST DETECTED
        Conn->>Acq: AUTO-REVERSAL (0400)
        Acq-->>Conn: Reversal OK
        Conn->>Core: Publish(GHOST_REVERSED_EVENT)
    end
```

### 3.3 SiP (Stand-in Processing) — Modo Offline

```mermaid
stateDiagram-v2
    [*] --> HEALTHY

    HEALTHY --> DEGRADED : DB Error > 3
    DEGRADED --> DEGRADED : Grava no PVC (Criptografado)
    DEGRADED --> DRAINING : Probe Success (DB Up)
    DRAINING --> DRAINING : Lê do PVC → Insere Banco (Rate Limited)
    DRAINING --> HEALTHY : Queue Empty

    Note right of DEGRADED: Transações em modo offline
    Note right of DRAINING: Sincronização assíncrona
```

## 4. Interfaces e Contratos

### gRPC Services (Internal)

**PaymentService** (Authorize Service):
- `Authorize(AuthorizeRequest) → AuthorizeResponse`: Processa autorização síncrona (< 3s)
- Chamado EXCLUSIVAMENTE pelo huginn-gateway
- Campos obrigatórios: merchant_id, amount_cents, currency, payment_method, card_token
- Response: status (APPROVED/DECLINED/ERROR), authorization_code, response_message

**SidecarService** (Data Plane):
- `GetPaymentContext(GetPaymentContextRequest) → PaymentContextResponse`: Busca contexto agregado (Merchant + Device + Taxas)
- Retorna: is_active, acquirer_id, feature_flags, merkle_proof, block_height, rule_signature
- Chamado pelo Core para cada transação

### Eventos RabbitMQ

**Exchanges/Queues:**
- `payment.events` (Topic): Eventos de transação (AUTHORIZED, GHOST_REVERSED, DECLINED)
- `settlement.events` (Topic): Eventos de lote (BATCH_CLOSED)

**Schemas:**
- `AuthorizedEvent`: transaction_id, merchant_id, amount_cents, status, authorization_code, response_code
- `GhostReversedEvent`: original_transaction_id, reason, acquirer_response_time_ms
- `BatchClosedEvent`: acquirer_id, transaction_count, total_amount, file_name

## 5. Dependências

| Módulo | Tipo | Criticidade | Impacto da Falha | Mitigação |
|--------|------|-------------|-----------------|-----------|
| **Yggdrasil Sidecar** | Intra-Pod gRPC | **CRÍTICA** | Panic na inicialização do Core | Crash Loop até Sidecar subir |
| **Conectores (Adquirentes)** | Inter-Pod gRPC | **ALTA** | Falha na autorização (502/504) | Circuit Breaker + Fail Fast |
| **Keycloak / Svalinn** | HTTP/gRPC | **MÉDIA** | Falha na rotação de chaves JWKS | Cache local + Grace Period |
| **Svalinn (Validator ID)** | gRPC | **CRÍTICA** | Falha na assinatura de blocos | SiP Buffer acumula blocos |
| **Vanir Master Data** | Via Sidecar | **ALTA** | Falha no roteamento (BIN/Brand) | Cache L1 em RAM (Sidecar) |

**Detalhamento:**

- **Yggdrasil Sidecar (localhost):** O Core delega TODAS operações de I/O de dados (DB, Cache, Eventos) para o Sidecar via gRPC localhost. Nunca fala diretamente com o banco.
- **Conectores:** Bulkheads isolados via Deployment separados. Falha em um não afeta os outros.
- **Vanir:** Dados de onboarding (afiliações, terminais lógicos) replicados no Sidecar e cacheados em L1.
- **Topologia:** Roteamento de shard + Cell determinado automaticamente pelo Sidecar (Topology API).

---

## 6. Padrões de Design

**Regras-as-Data:** Lógica de negócio = documentos JSON estruturados armazenados no Yggdrasil. Sem Lua/Wasm.

**Verifiable Execution:** Cada passo gera rastro verificado via assinatura (Svalinn). Binário é um "Runner" genérico.

**Statelessness Puro:** Zero estado local. Escala horizontal infinita.

**Ghost Transaction Handling:** Detecção automática de respostas tardias + reversão automática sem consulta ao banco (Blind Reversal).

**Idempotência Estrita:** Chave de idempotência obrigatória em requisições.

---

## 7. Configuração Crítica

| Variável | Valor Padrão | Descrição |
|----------|--------------|-----------|
| `CONTEXT_DEADLINE` | 15s | Timeout de negócio absoluto |
| `DRAIN_RATE_LIMIT_RPS` | 10 req/s | Proteção ao sair do SiP |
| `DRAIN_BATCH_SIZE` | 50 registros | Controle de RAM durante drenagem |
| `MAX_CPU_THRESHOLD` | 70% | Pausa drenagem se tráfego subir |

---

## 8. Observabilidade

**Métricas Obrigatórias:**
- `payment_approval_rate` (Gauge): Taxa de aprovação em janela 5min
- `payment_volume_total` (Counter): Volume financeiro em centavos
- `ghost_transactions_total` (Counter): Transações órfãs detectadas
- `grpc_latency_seconds` (Histogram): Latência do processamento interno (p95, p99)
- `sip_trigger_count` (Counter): Quantas vezes modo offline foi ativado
- `connector_circuit_state` (Gauge): Estado do disjuntor por conector

**Tracing:**
- Span principal: `Huginn.Authorize`
- Tags obrigatórias: merchant_id, amount_cents, response_code, retry_count
- NUNCA incluir PAN, PIN, Track Data nos spans

---

## Referências Rápidas

- **ADR-PAY-001:** Statelessness Puro
- **ADR-PAY-006:** Ghost Transactions
- **ADR-PAY-008:** Stand-in Processing (SiP)
- **ADR-PAY-009:** Bulkhead de Conectores
- **RULE-001:** Regra de Centavos (centavos determinam RC)
- **RULE-002:** Regra de Timeout (35 segundos de delay para TID/MID com flag)

**Para detalhes completos:** veja o ARCHITECTURE-OVERVIEW.md (v3.1) no mesmo diretório.
