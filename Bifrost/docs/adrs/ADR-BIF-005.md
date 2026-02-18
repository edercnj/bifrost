# ADR-BIF-005 — Event Sourcing + immuDB para Auditoria Imutável

## Status
**Proposto**

## Data
2026-02-17

## Contexto

### Requisitos Regulatórios e de Negócio

O **Bifrost** é um simulador de autorizador de transações financeiras operando sob rigoroso escrutínio regulatório:

1. **BACEN (Banco Central do Brasil):** Resolução 4.893 exige rastreabilidade completa de todas as operações financeiras, com registro imutável de quem fez o quê, quando e por que.

2. **PCI-DSS (Payment Card Industry Data Security Standard):** Requisito 10 exige logging detalhado de todos os acessos a dados sensíveis (PAN, PIN), com integridade garantida.

3. **Lei Geral de Proteção de Dados (LGPD):** Artigo 7º exige consentimento com comprovação documentada de autorização.

4. **Non-Repudiation (Não Repudiação):** Um participante não pode negar que uma transação ocorreu ou foi autorizada por ele. Isso requer **prova criptográfica** de quem assinou o quê.

### Limitações do Modelo Tradicional

Atualmente, o **Bifrost** persiste transações em **PostgreSQL** via Panache:

```java
@Transactional
public void persistTransaction(Transaction tx) {
    repository.persist(tx);
}
```

**Problemas:**

1. **Mutabilidade:** Um administrador pode atualizar uma transação histórica (mesmo acidentalmente):
   ```sql
   UPDATE simulator.transactions
   SET response_code = '00'
   WHERE id = 12345;
   -- ⚠️ Auditoria comprometida
   ```

2. **Auditoria Fraca:** PostgreSQL oferece apenas logs de WAL (Write-Ahead Logs), que são:
   - Desacoplados da aplicação
   - Complexos de reconstituir em caso de crash
   - Não verificáveis criptograficamente

3. **Falta de Non-Repudiation:** Sem assinatura digital, é impossível provar que o servidor X foi quem autorizou a transação Y em um tribunal.

4. **Compliance Custoso:** Auditorias BACEN e compliance PCI-DSS exigem reconstrução manual de "audit trails", consumindo recursos.

### Visão do Yggdrasil

O **Yggdrasil** (plataforma de dados de Bifrost) já estabelece que:

- **Ledger (immuDB):** É a "Fonte de Verdade" imutável (seção 2.1 da ARCHITECTURE-OVERVIEW).
- **World State (YugabyteDB):** É a "Vista Consultável" materializada a partir do Ledger (seção 3.1).
- **Sidecar:** Valida integridade via **Merkle Proofs** (seção 4.3).
- **Controller:** Comita block headers assinados no immuDB Global Ledger (seção 4.2).

**Decisão:** Ampliar este padrão para as **transações do Bifrost** (simulador de autorizador).

## Decisão

### Arquitetura: Event Sourcing + immuDB

Adotar um modelo **Event Sourcing** onde:

1. **Todos os eventos financeiros** (transações ISO 8583, decisões de autorização, reversais) são registrados como **eventos imutáveis** no **immuDB** (append-only journal).

2. **YugabyteDB** mantém o estado atual (World State) via projeções atualizadas a partir do Ledger.

3. **Yggdrasil Sidecar** valida integridade de qualquer dado lido, comparando-o contra a **Merkle Root** criptograficamente assinada no **Global Ledger**.

### Componentes Principais

#### 1. immuDB — Authenticated Ledger (Append-Only Journal)

**Papel:** Armazenar o histórico **permanente e imutável** de todos os eventos financeiros.

**Estrutura de Dados:**

```java
// Evento de Transação (serializado em immuDB)
public record FinancialEvent(
    String eventId,           // UUID único
    String eventType,         // "DEBIT_SALE", "REVERSAL", "AUTHORIZATION", "DENY"
    long timestamp,           // Timestamp em nanos
    String mti,               // "1200", "1210", "1420", etc.
    String stan,              // STAN da transação
    String merchantId,        // MID
    String terminalId,        // TID
    long amountCents,         // Valor em centavos (nunca usar float)
    String responseCode,      // "00", "51", "96", etc.
    String decision,          // "APPROVED", "DENIED", "ERROR"
    String decisionReason,    // "CENTS_RULE_APPROVED", "TIMEOUT_SIMULATED", etc.
    Map<String, String> fields, // DE-2..128 parseados (sem PAN completo)
    String proposerId,        // ID do Sidecar/Pod que selou (assinatura)
    String signature,         // Ed25519(event_bytes) — prova criptográfica
    String blockHeight,       // Altura do bloco no Sidecar local
    String previousEventHash  // SHA-256(evento anterior) — cadeia de hashes
) {}
```

**Escrita (Write Path):**

```
Huginn (Executor)
    ↓
1. Criar FinancialEvent com fields parseados
    ↓
2. Assinar com Sidecar Private Key (Svalinn-issued)
    ↓
3. Enviar para immuDB (append-only)
    ↓
4. immuDB retorna Block Height + Merkle Root
    ↓
5. Sidecar publica Header no Global Ledger (immuDB control plane)
    ↓
6. Atualizar YugabyteDB World State (cache)
```

**Leitura (Read Path):**

```
Relatório de Auditoria
    ↓
1. Sidecar recupera evento do immuDB
    ↓
2. Sidecar recompõe Merkle Proof (sibling hashes até raiz)
    ↓
3. Sidecar entrega: Evento + Merkle Proof + Block Header assinado
    ↓
4. Cliente verifica: Hash(Evento) + Proof == Root no Global Ledger
    ↓
5. Prova de autenticidade matemática ✓
```

#### 2. YugabyteDB — World State (CQRS Read Model)

**Papel:** Permitir queries SQL complexas sem varrer a janela completa do Ledger.

**Tabelas Projetadas:**

```sql
-- Projeção de transações (atualizada via evento do immuDB)
CREATE TABLE simulator.transactions_materialized (
    id BIGSERIAL PRIMARY KEY,
    event_id UUID UNIQUE NOT NULL,      -- FK para immuDB
    mti VARCHAR(4) NOT NULL,
    stan VARCHAR(6) NOT NULL,
    merchant_id VARCHAR(15) NOT NULL,
    terminal_id VARCHAR(8) NOT NULL,
    amount_cents BIGINT NOT NULL,
    response_code VARCHAR(2) NOT NULL,
    decision VARCHAR(20) NOT NULL,
    decision_reason VARCHAR(100),
    block_height BIGINT NOT NULL,       -- Referência a bloco
    merkle_root BYTEA NOT NULL,         -- Raiz de Merkle do bloco
    proposer_signature BYTEA NOT NULL,  -- Assinatura digital
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),

    INDEX idx_transactions_stan_merchant (stan, merchant_id, created_at),
    INDEX idx_transactions_response_code (response_code, created_at),
    CONSTRAINT uq_event_id UNIQUE (event_id)
);

-- Auditoria de Mudanças (para compliance LGPD + PCI)
CREATE TABLE simulator.audit_log (
    id BIGSERIAL PRIMARY KEY,
    event_id UUID NOT NULL,
    action VARCHAR(50),              -- "READ", "UPDATE", "DELETE"
    actor VARCHAR(100),              -- Usuário/sistema que fez
    timestamp TIMESTAMP WITH TIME ZONE,
    ip_address INET,
    result VARCHAR(20)               -- "SUCCESS", "DENIED"
);
```

#### 3. Yggdrasil Controller — Consensus & Sealing

**Papel:** Orquestrar o selamento de blocos e publicação de headers no Global Ledger.

**Processo de Selagem (1 bloco a cada 1s ou 100 eventos):**

```
MemPool (Sidecar local)
    ↓ [100 FinancialEvents acumulados]
    ↓
1. Construir Merkle Tree dos 100 eventos
    ↓
2. Calcular Merkle Root (SHA-256)
    ↓
3. Criar Block Header:
    {
      block_height: 1052,
      previous_hash: SHA256(header_1051),
      merkle_root: <raiz calculada>,
      timestamp: <nanos>,
      proposer_id: <validator_id>,
      signature: Ed25519(header_bytes)  ← Sidecar assina com chave privada
    }
    ↓
4. Publicar Header no Global Ledger (immuDB control plane)
    ↓
5. Armazenar bloco completo (com eventos) localmente (backup)
    ↓
6. Projetar eventos no YugabyteDB World State
```

**Validação (Controller):**

```
Global Ledger (immuDB)
    ↓
1. Receber novo Header do Sidecar A (block_height=1052)
    ↓
2. Verificar assinatura: SignatureVerify(header, sidecar_a_pubkey) ✓
    ↓
3. Verificar cadeia: header.previous_hash == last_header.hash ✓
    ↓
4. Verificar Merkle root: Hash(events) + Proof == header.merkle_root ✓
    ↓
5. Inserir no immuDB (append-only)
    ↓
6. Atualizar "chain head" para Stamp A
```

### CQRS Pattern

| Aspecto         | Responsável       | Tecnologia          |
| :-------------- | :---------------- | :------------------ |
| **Event Write** | Sidecar Sealer    | immuDB (append-only)|
| **Event Read**  | Sidecar Verifier  | immuDB (read-only)  |
| **State Write** | Stream Processor  | YugabyteDB (SQL)    |
| **State Read**  | Analytics/UI      | YugabyteDB (SQL)    |

### Segurança e Compliance

#### Non-Repudiation (Não Repudiação)

Cada evento é assinado digitalmente (Ed25519) pelo Sidecar:

```java
// Assinatura no evento
byte[] eventBytes = event.toBytes();  // Serializar
byte[] signature = Ed25519.sign(eventBytes, sidecar_private_key);

// Verificação posterior (regulador/auditoria)
boolean valid = Ed25519.verify(eventBytes, signature, sidecar_public_key);
```

**Benefício:** Impossível negar a autoria. O regulador pode verificar que o servidor X autorizou a transação Y em data Z.

#### Integridade Criptográfica

Merkle Tree + assinatura de block header:

```
Block #1052
├── Event 1 → Hash A1
├── Event 2 → Hash A2
├── Event 3 → Hash A3
└── Event 4 → Hash A4

Merkle Tree:
       Root (assinado)
      /        \
    H12        H34
   /  \       /  \
  A1  A2    A3   A4
```

Se alguém tentar modificar Event 2:
- Hash A2 muda
- H12 muda
- Root muda
- Assinatura fica inválida

**Resultado:** Impossível falsificar sem detectar.

#### Dados Sensíveis

No immuDB, **NUNCA armazenar:**
- PAN completo → armazenar hash (SHA-256)
- PIN Block → NUNCA, nem em hashes
- CVV/CVC → NUNCA
- Track Data → NUNCA

**Estratégia:**
```java
public record FinancialEvent {
    String panHash,           // SHA256("411111" + "1111"), mascarado
    // ... sem pin_block, sem cvv
}
```

## Consequências

### Positivas

| Consequência | Valor de Negócio | Impacto Técnico |
| :--- | :--- | :--- |
| **Non-Repudiation** | Reguladores não podem contestar logs. Transações assinadas digitalmente. | Ed25519 + immuDB append-only. |
| **Auditoria Automática** | BACEN/PCI-DSS satisfeito sem reconstrução manual. | Event Sourcing nativo. |
| **Compliance LGPD** | Prova de consentimento: timestamp + assinatura. | Audit trail imutável. |
| **Forensics** | Reconstruir estado em qualquer ponto no tempo. | Replay de eventos. |
| **Integridade Garantida** | Impossível falsificar história sem detectar (Merkle). | Prova criptográfica. |
| **Escalabilidade de Leitura** | YugabyteDB materializa índices. Queries rápidas mesmo com milhões de eventos. | CQRS pattern. |

### Negativas / Trade-offs

| Consequência | Impacto | Mitigação |
| :--- | :--- | :--- |
| **Armazenamento** | immuDB é append-only: cresce indefinidamente. 1M transações/dia = ~2TB/ano em immuDB raw. | Compaction + Archive (S3 Glacier) após 7 anos (retenção legal). |
| **Latência de Escrita** | Serializar + assinar + escrever em immuDB = +10-50ms por transação. | Batch events (100x/segundo). Async writes (non-blocking). |
| **Complexidade Operacional** | 2 bancos (immuDB + YugabyteDB) vs 1 (PostgreSQL só). | IaC com Kubernetes Operator. Automação. |
| **Eventual Consistency** | YugabyteDB fica "atrasado" de immuDB de 1-5s. | Aceitável para auditoria. Rejeiçõs precisam de consistência forte (usar immuDB direto). |
| **Key Management** | Sidecar precisa guardar chave privada Ed25519. Exposição = risco crítico. | Svalinn (Key Authority) + Hardware Security Module (HSM) no futuro. |

### Riscos

| Risco | Probabilidade | Impacto | Mitigação |
| :--- | :--- | :--- | :--- |
| **immuDB Indisponível** | Média (2-3x/ano em produção) | Sidecar não consegue selar blocos. Huginn barra. | Stand-in Processing (SiP): buffer local, sync posterior. |
| **Chave Privada Comprometida** | Baixa (key rotation + HSM) | Falsificar assinaturas. Auditoria perdida. | Svalinn authority + audit log de rotação. |
| **Storage Runaway** | Média (crescimento exponencial) | Custo operacional explode. | Política agressiva de archival + compaction. |
| **Merkle Root Mismatch** | Muito Baixa (testado em testes unitários) | Bloco rejeitado. | Testes parametrizados de Merkle Tree. |

## Alternativas Consideradas

### 1. Audit Table em PostgreSQL (Rejeitada)

```sql
CREATE TABLE simulator.audit_trail (
    transaction_id BIGINT,
    old_values JSONB,
    new_values JSONB,
    changed_at TIMESTAMP,
    changed_by VARCHAR(100)
);
```

**Problema:** Um admin ainda pode fazer:
```sql
DELETE FROM audit_trail WHERE transaction_id = 12345;
```

**Conclusão:** Mutável. Não serve para non-repudiation.

### 2. Kafka Log Compaction (Rejeitada)

Usar tópico Kafka como journal imutável.

**Problema:**
- Kafka não é criptograficamente verificável
- Sem assinatura digital
- Sem Merkle Proofs
- Retenção é configurável (pode ser truncada)

**Conclusão:** Não atende compliance regulatório.

### 3. Blockchain Público / Hyperledger (Rejeitada)

Usar Hyperledger Fabric para consenso distribuído.

**Problema:**
- Overhead de latência (100-500ms por bloco)
- Múltiplos nós ordenadores = complexidade
- Acoplamento com rede externa
- Custos de transação (gas)

**Conclusão:** Overkill para simulador interno. immuDB é suficiente.

## Referências

### ADRs Relacionados
- **ADR-BIF-001:** Arquitetura Hexagonal do Bifrost
- **ADR-BIF-003:** Integração com Yggdrasil Sidecar
- **ADR-BIF-007:** Kubernetes Deployment & Cloud-Agnostic
- **ADR-BIF-009:** OpenTelemetry para Observabilidade

### Documentação Yggdrasil
- **ARCHITECTURE-OVERVIEW.md** (seção 3.1): "World State vs Ledger"
- **yggdrasil-controller.md** (seção 3.2): "Commit de Bloco & Consenso"
- **yggdrasil-sidecar.md** (seção 3.1): "Merkle Verifier"

### Regulamentos e Compliance
- **Resolução 4.893 (BACEN):** Rastreabilidade de operações financeiras
- **PCI-DSS Requirement 10:** Logging detalhado de acessos
- **LGPD Artigos 6-7:** Consentimento documentado
- **RFC 2104 (HMAC):** Message Authentication Code
- **RFC 8032 (EdDSA):** Edwards-Curve Digital Signature Algorithm

### Tecnologias
- **immuDB Documentation:** https://docs.immudb.io
- **YugabyteDB CQRS:** https://docs.yugabyte.com/latest/architecture/
- **Merkle Trees:** https://en.wikipedia.org/wiki/Merkle_tree

## Implementação (Roadmap)

### Fase 1: immuDB Setup (Sprint 1-2)
- [ ] Deploy immuDB no k8s (Stamp de Gestão)
- [ ] Schema `financial_events` table
- [ ] Testes de integridade criptográfica

### Fase 2: Event Sourcing (Sprint 3-5)
- [ ] Adaptar `IsoMessageHandler` para emit FinancialEvent
- [ ] Integrar Sidecar Sealer (selagem de blocos)
- [ ] Assinatura digital (Ed25519)

### Fase 3: Projeção (Sprint 6-8)
- [ ] Stream Processor (Kafka/RabbitMQ) → projeta em YugabyteDB
- [ ] Tabela `transactions_materialized`
- [ ] Índices de query

### Fase 4: Auditoria & Compliance (Sprint 9-10)
- [ ] Audit log table
- [ ] API de verificação de integridade
- [ ] Relatório BACEN exportável

### Fase 5: Testes & Production (Sprint 11-12)
- [ ] Testes de Merkle Tree (parametrizados)
- [ ] Smoke tests (verificação de assinatura)
- [ ] Load tests (throughput immuDB vs YugabyteDB)
- [ ] Disaster recovery (restore de backup immuDB)

## Critérios de Sucesso

- [ ] Todo evento financeiro gravado no immuDB com assinatura válida
- [ ] Merkle Proofs verificáveis contra Global Ledger
- [ ] YugabyteDB 100% sincronizado com immuDB (lag < 5s P99)
- [ ] Relatório de auditoria BACEN exportável em < 5 segundos
- [ ] Throughput: 50K TPS no simulador sem degradação
- [ ] Startup native binary: < 100ms
- [ ] RSS memory: < 256MB (com 7 dias de cache)

## Decisores

- Arquiteto de Dados (Bifrost)
- Lead de Segurança
- Product Owner (Compliance)

## Data de Decisão

2026-02-17

## Status de Aceitação

🔄 **Revisão em Progresso**
