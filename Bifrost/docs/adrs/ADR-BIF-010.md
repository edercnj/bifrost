# ADR-BIF-010 — Padrão de Timeouts End-to-End da Plataforma

**Status:** Proposed
**Data:** 2026-02-17
**Autor(es):** Arquitetura Bifrost
**Referências:** ADR-BIF-002, ADR-BIF-004, ARCHITECTURE-OVERVIEW (Muninn, Huginn, Bifrost)

---

## Contexto

Atualmente, a plataforma Bifrost possui **contradições e inconsistências em timeouts** entre suas camadas de processamento. Os documentos de arquitetura mostram:

### Contradições Identificadas

| Camada | Documento | Timeout 1 | Timeout 2 | Conflito |
|--------|-----------|-----------|-----------|----------|
| **Muninn (Edge SDK)** | ARCHITECTURE-OVERVIEW | CDN Connect: 3000ms | Request: 10000ms | Qual valor base para retry? |
| **Muninn (Edge SDK)** | ARCHITECTURE-OVERVIEW | Transaction: 15000ms | Jitter: 0-5000ms | Timeout efetivo entre 15s-20s |
| **Huginn (Orquestrador)** | ARCHITECTURE-OVERVIEW | CONTEXT_DEADLINE: 15s | — | Desist antes de 15s, mas SDK permite até 15s ou mais |
| **Bifrost (Plataforma)** | ARCHITECTURE-OVERVIEW | p99 latência: 200ms | — | Não define orçamento total de timeout |

### Impacto

1. **Falta de orçamento total:** Não há "budget" explícito para timeout end-to-end (Edge → Huginn → Sidecar → Banco → Resposta)
2. **Comportamento não determinístico:** Clientes (Muninn) podem ter timeouts assimétricos dependendo de qual valor usam
3. **Gestão de Ghost Transactions:** Huginn identifica como "Ghost Transaction" se resposta chegar após desistir (>15s), mas Muninn pode estar aguardando mais
4. **Falta de deadline propagation:** gRPC deadlines não são explicitamente propagados com valores específicos entre camadas
5. **Retry ineficiente:** Jitter de até 5s em retry sem orçamento global resulta em risco de exceder timeout

### Necessidade

Estabelecer um **orçamento de timeout centralizado e em cascata** que:
- Garanta previsibilidade para clientes financeiros
- Evite Ghost Transactions por discordância entre layers
- Permita retry/failover sem exceder limite global
- Respeite SLAs regionais (p99 < 200ms para célula local, > 200ms para célula remota)

---

## Decisão

Adotaremos o **modelo de cascata de timeouts com orçamento total de 30 segundos**, propagado via gRPC deadline do cliente até a camada de persistência. O orçamento é dividido como segue:

### Orçamento Global: 30 segundos (Time Budget)

```
┌─────────────────────────────────────────────────────────────┐
│ CLIENTE (Muninn) — Total Budget: 30s                        │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│ ┌─ Edge (Muninn): 10s                                      │
│ │  ├─ CDN Connect: 3s                                      │
│ │  ├─ Request processing + retry window: 5s                │
│ │  ├─ Seed fallback: 2s                                    │
│ │  └─ Subtotal: 10s (reserva 20s para camadas abaixo)    │
│ │                                                          │
│ ├─ Huginn Orchestrator (Network + Processing): 5s         │
│ │  ├─ Network latency (p99): 1s                            │
│ │  ├─ Orchestration logic: 3s                              │
│ │  ├─ Circuit Breaker evaluation: 1s                       │
│ │  └─ Subtotal: 5s (total consumido: 15s)                │
│ │                                                          │
│ ├─ Yggdrasil Sidecar → Store: 3s                           │
│ │  ├─ Network latency (p99): 0.5s                          │
│ │  ├─ Store processing: 2s                                 │
│ │  ├─ Subtotal: 3s (total consumido: 18s)                │
│ │                                                          │
│ ├─ YugabyteDB (Store) → immuDB (Consensus): 2s            │
│ │  ├─ Network round-trip: 0.5s                             │
│ │  ├─ immuDB write + Proof-of-Authority: 1.5s             │
│ │  └─ Subtotal: 2s (total consumido: 20s)                │
│ │                                                          │
│ ├─ Reserve (Reversal + Ghost Tx handling): 10s             │
│ │  ├─ Blind Reversal processing: 8s                        │
│ │  ├─ Network stack clearing: 2s                           │
│ │  └─ Subtotal: 10s (total consumido: 30s)               │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

### Tabela Consolidada: Timeouts por Componente

| **Layer** | **Componente** | **Timeout** | **Tipo** | **Justificativa** | **Ação Timeout** |
|-----------|---|---|---|---|---|
| **Muninn (Edge)** | CDN Connect | 3s | Fixo | P99 latência CDN | Failover para Seed |
| | Seed Connect | 5s | Fixo | Latência de fallback | Retry com jitter |
| | Request Timeout (retry window) | 5s | Janela | Evita retry infinito | Failover/Deny |
| | Total Muninn | **10s** | **Budget** | Reserve 20s para downstream | Rejeit de mercado |
| **Huginn** | Network Latency (p99) | 1s | Observável | Medido em produção | Retry/Circuit |
| | Orchestration Processing | 3s | Variável | Regras de negócio + decisão | Fallback a SiP |
| | Circuit Breaker State Check | 1s | Fixo | Quick evaluation | Continue/Open |
| | Total Huginn | **5s** | **Budget** | After Muninn, before Sidecar | Ghost Tx se >15s |
| **Yggdrasil Sidecar** | Network to Store | 0.5s | Observável | p99 intra-datacenter | Retry/Queue |
| | Store Communication | 2s | Variável | Read-write + coordination | Local fallback |
| | Total Sidecar | **3s** | **Budget** | Local cell resilience | Drain SiP queue |
| **YugabyteDB Store** | Query Execution | 1.5s | Variável | ACID guarantee | Timeout exception |
| | Snapshot Isolation (snapshot_read_time_limit) | 0.5s | Fixo | Prevent long scans | Force commit |
| **immuDB (Consensus)** | Proof-of-Authority Write | 1.5s | Variável | PoA consensus + audit log | Retry immeq |
| | Network to Svalinn | 0.5s | Observável | P99 consensus latency | Accept local only |
| | Total Consensus | **2s** | **Budget** | Immutable proof requirement | Mark pending |
| **Reserve (Recovery)** | Blind Reversal Initiation | 5s | Variável | Detect + initiate reversal | Queue offline |
| | Reversal Proof Generation | 2s | Fixo | Crypto signature | Use stored proof |
| | Network Propagation | 1s | Observável | Reversal broadcast | Store locally |
| | Ghost Transaction Handler | 2s | Variável | Late response processing | Accept after verify |
| | Total Reserve | **10s** | **Budget** | Ultimate fallback layer | Manual review |
| **TOTAL END-TO-END** | **Cliente → Resposta** | **30s** | **Global** | Financial transaction SLA | Transaction denied |

### Mecanismo de Deadline Propagation (gRPC)

```proto
// Exemplo: Muninn → Huginn via gRPC
// Muninn (Cliente):
deadline = now() + 30 seconds
// Header HTTP/2: grpc-timeout: 30S (RFC 7230)

// Huginn (Servidor):
// Recebe deadline = T+30s
// Consome 5s de processamento
// Propaga para Sidecar com deadline = T+25s
// Sidecar propaga para Store com deadline = T+22s
// Store propaga para immuDB com deadline = T+20s

// Se algum componente não terminar até seu deadline:
// - Retorna Status.DEADLINE_EXCEEDED (gRPC code 4)
// - Trigger Blind Reversal if past point of no return
```

### Regras de Decisão Baseadas em Timeout

| **Checkpoint (ms)** | **Estado** | **Ação** | **Reversibilidade** |
|-----|---|---|---|
| 0 - 3000 | Edge (Muninn) | Retry no cliente | Total (nenhum estado remoto) |
| 3000 - 10000 | Edge → Huginn | Failover para Seed | Total (pode abort Huginn) |
| 10000 - 15000 | Huginn Processing | Accept SiP (Stand-in) | Parcial (Ghost Tx aceita) |
| 15000 - 18000 | Sidecar → Store | Commit local, async sync | Parcial (eventual consistency) |
| 18000 - 20000 | Store → Consensus | Blind Reversal se falha | Parcial (prova offline) |
| 20000 - 30000 | Recovery Phase | Accept (assume committed) | Mínima (reversal em background) |
| > 30000 | Timeout Absoluto | Reject cliente, reversal | Mínima (manual review) |

---

## Consequências

### Positivas

1. **Previsibilidade**: Clientes (Muninn, Huginn, etc.) sabem exatamente quanto tempo têm antes de desistir
2. **Sem Ghost Transactions**: Huginn desiste em T+15s, mas cliente já tem timeout em T+10s (Muninn) ou T+15s (Huginn), evitando respostas tardias que ninguém aguarda
3. **Retry Determinístico**: Jitter máximo de 5s em Muninn fica dentro do budget (10s), permitindo até 2 retries
4. **Resiliência em Cascata**: Reserve de 10s permite Blind Reversal e stand-in processing sem exceder SLA
5. **Observabilidade**: Deadline propagation em gRPC permite tracing exato de onde timeout ocorreu
6. **Conformidade Regulatória**: 30s alinha com timeout padrão de sistemas financeiros (ISO 8583, PCI DSS recomenda 30-60s)

### Negativas

1. **Configuração Rígida**: Se um componente é mais lento que o esperado, timeout pode ser muito curto
   - Mitigação: Monitoramento contínuo de p99 latency, ajustes trimestrais baseados em telemetria
2. **Timeout em Cascata = Amplificação de Falhas**: Se Muninn tira 10s e Huginn também tira 5s, sobra apenas 15s para recover
   - Mitigação: Reserve de 10s + Blind Reversal reduz impacto
3. **Complexidade Operacional**: Equipe precisa entender propagação de deadline, gRPC status codes, e rotas de recovery
   - Mitigação: Documentação + alertas automáticos em timeouts anormais

### Riscos

1. **Timeout Falso (False Positive)**: Network spike (p99 = 500ms em vez de 200ms) causa abort desnecessário
   - Probabilidade: Média | Impacto: Alto | Mitigação: Circuit Breaker + exponential backoff + jitter
2. **Blind Reversal Ineficiente**: Se transação foi commitada mas cliente não recebeu resposta, Blind Reversal pode falhar
   - Probabilidade: Baixa | Impacto: Crítico | Mitigação: Prova offline + audit log em immuDB
3. **Reserve de 10s Insuficiente**: Se reversal leva > 10s em situação de alta carga, timeout global é excedido
   - Probabilidade: Baixa | Impacto: Alto | Mitigação: Queue offline + processing em background, cliente accept timeout como sucesso relativo

---

## Alternativas Consideradas

### Alternativa 1: Sem Política Global (Status Quo)

**Descrição**: Cada camada define seu próprio timeout sem orçamento total.

**Prós**:
- Flexibilidade máxima per-layer
- Sem necessidade de coordenação entre times

**Contras**:
- Ghost Transactions continuam ocorrendo
- Comportamento não determinístico
- Impossível garantir SLA clientesfim
- Problemas de observabilidade (não sabe quem consumiu tempo)

**Conclusão**: ❌ Rejeitada — problema motivador persiste

---

### Alternativa 2: Timeout Único Flat (Single Ceiling)

**Descrição**: Todos os componentes têm limite global único de 30s sem subdivisão.

**Exemplo**:
```
Muninn: 30s timeout
Huginn: 30s timeout
Sidecar: 30s timeout
Store: 30s timeout
```

**Prós**:
- Simples de implementar
- Evita cascata de timeouts

**Contras**:
- Desconhecer onde gasta-se tempo
- Componente rápido pode deixar componente lento exceder budget
- Sem deadline propagation = sem tracing
- Retry indefinido em Muninn por 30s = latência variável

**Conclusão**: ❌ Rejeitada — falta precisão e determinismo

---

### Alternativa 3: Timeouts Adaptativos (Baseado em Histórico)

**Descrição**: Sistema aprende percentis de latência (p50, p75, p95, p99) e ajusta timeout dinamicamente.

**Exemplo**:
```
timeout = p99_latency + buffer
Muninn: timeout = 5s (se p99=1s)
Huginn: timeout = 8s (se p99=3s)
```

**Prós**:
- Se comporta otimamente em operação normal
- Detecta degradação automaticamente
- Sem "false positives" por configuração rígida

**Contras**:
- Complexidade implementação (requer ML/histórico)
- Instável durante anomalias (timeout muda durante incident)
- Difícil de debugar (números mudam constantemente)
- Não permite reserva previsível para recovery

**Conclusão**: ⚠️ Considerada para futuro — por enquanto muito complexa

---

### Alternativa 4: Timeouts Assimétricos por Tipo de Transação

**Descrição**: Autorização (rápida) vs Reversal (lenta) vs Ghost Tx handling (muito lenta) têm budgets diferentes.

**Exemplo**:
```
Authorization: 10s total
Reversal: 15s total
Ghost Tx Recovery: 30s total
```

**Prós**:
- Otimizado para cada caso de uso
- Autorização não paga custo de reversal

**Contras**:
- Mais 3x linhas de configuração
- Complexidade aumenta (diferentes paths, testes)
- Ainda precisa coordenação entre camadas

**Conclusão**: ⚠️ Possível futura otimização — por enquanto, ADR-BIF-010 estabelece baseline

---

## Implementação

### Muninn (Cliente)

```java
// Configuração
final int TOTAL_DEADLINE_SECONDS = 30;
final int EDGE_BUDGET_SECONDS = 10;
final int CDN_CONNECT_TIMEOUT_MS = 3000;
final int SEED_CONNECT_TIMEOUT_MS = 5000;

// Em cada requisição
Instant deadline = Instant.now().plusSeconds(TOTAL_DEADLINE_SECONDS);
metadata.set("grpc-timeout", TOTAL_DEADLINE_SECONDS + "S");  // RFC 7230

// Retry logic
int elapsedSeconds = (int) Duration.between(requestStart, Instant.now()).getSeconds();
if (elapsedSeconds > EDGE_BUDGET_SECONDS) {
    // Fallback to failover (não retry)
    return failoverToSeed();
}
```

### Huginn (Servidor Orquestrador)

```java
// Receber deadline do cliente
Duration timeRemaining = deadline.minus(Instant.now());
if (timeRemaining.getSeconds() < 5) {
    // Huginn já não tem budget, retorna erro
    return Status.DEADLINE_EXCEEDED;
}

// Propagar para Sidecar
newDeadline = deadline.minus(Duration.ofSeconds(5)); // Reserve 5s para Huginn
callSidecar(request, newDeadline);
```

### Circuit Breaker (baseado em timeout)

```java
// Se timeout rate > 10% em últimos 30s:
if (timeoutRate > 0.10) {
    state = OPEN;  // Para de enviar requisições
    // Fallback: Huginn entra em SiP mode
    return standInProcessing(request);
}
```

### Observabilidade

```yaml
# Prometheus metrics
grpc_request_duration_seconds
  labels: [path, method, grpc_status]
  # Alertar se p99 > 1s (Muninn → Huginn)
  # Alertar se p99 > 0.5s (Huginn → Sidecar)
  # Alertar se p99 > 0.2s (Sidecar → Store)

timeout_exceeded_total
  labels: [layer, component, reason]
  # reason: NETWORK | PROCESSING | RESOURCE_EXHAUSTION
```

---

## Referências

1. **ADR-BIF-002** — Client-Side Load Balancing (CSLB) e Failover Strategy
   - Define retry logic e circuit breaker patterns que esta decisão implementa

2. **ADR-BIF-004** — Stand-in Processing (SiP) e Ghost Transactions
   - Define como lidar com timeouts após point of no return

3. **Muninn/docs/ARCHITECTURE-OVERVIEW.md** — Edge SDK Timeout Specifications
   - Fonte de timeouts: 3s CDN, 5s Seed, 15s transaction, 5s jitter

4. **Huginn/docs/ARCHITECTURE-OVERVIEW.md** — Orchestrator Timeout and SiP
   - Fonte: 15s CONTEXT_DEADLINE, circuit breaker patterns, ghost transaction detection

5. **Bifrost/docs/ARCHITECTURE-OVERVIEW.md** — Platform-Wide SLA and Latency Targets
   - p99 < 200ms para célula local, justificativa para budgets de rede

6. **ISO 8583-1 (Financial Transaction Processing)** — Standard Timeout Recommendations
   - 30s é padrão de indústria para transações financeiras

7. **gRPC Status Codes** — RFC 7230 (Deadline Propagation)
   - Mecanismo técnico: `grpc-timeout` header, deadline context propagation

---

## Decisões Relacionadas

- **ADR-BIF-002**: CSLB e failover (como implementar retry dentro de 10s)
- **ADR-BIF-004**: SiP e Ghost Transactions (como usar reserve de 10s)
- **ADR-BIF-006**: Monitoring e Alerting (como observar timeouts em produção)
- **ADR-BIF-011** (futuro): Adaptive Timeouts (se baseline se mostrar inadequada)

---

## Log de Decisão

| Data | Evento | Nota |
|------|--------|------|
| 2026-02-17 | Proposta | Resolvendo contradições entre Muninn (15s), Huginn (15s), e comportamento observado |
| 2026-02-17 | Análise de Alternativas | Rejeitadas: sem política global, timeout flat, assimétrico |
| TBD | Review Arquitetura | Aprovação de Muninn, Huginn, Yggdrasil teams |
| TBD | Implementação | Merging em sprint ONDA-0 |
| TBD | Validação em Produção | Monitoramento de timeout rates por 1 mês |

