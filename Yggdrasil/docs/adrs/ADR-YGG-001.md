# ADR-YGG-001: Caminho de Escrita — Sidecar → YugabyteDB vs Sidecar → immuDB

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Eder
**Compatibilidade:** Yggdrasil 3.0.0+
**Decisão Relacionada:** ADR-DATA-002, ADR-DATA-012

---

## Contexto

O Yggdrasil opera em um modelo dual de persistência:

1. **yggdrasil-sidecar.md** descreve escritas indo para o YugabyteDB (World State operacional).
2. **yggdrasil-store.md** menciona immuDB como journal auditável (Ledger).
3. **ARCHITECTURE-OVERVIEW** menciona ambos sem clareza na divisão de responsabilidades.

**Problema:** Quando o Sidecar persiste uma transação (ex: `INSERT INTO transactions`), para onde vai?
- YugabyteDB? Direto para o banco operacional.
- immuDB? Para manter o histórico imutável.
- Ambos? Qual é a estratégia de sincronização?

Sem clareza, corre-se o risco de:
- Duplicação de dados
- Inconsistência entre World State e Ledger
- Falta de auditoria se escrever apenas em YugabyteDB
- Latência duplicada se escrever em ambos sincronamente

---

## Decisão

**Adotar Dual Write Path com Separação de Responsabilidades:**

### 1. Sidecar → YugabyteDB (Operacional)
- **O quê:** Comandos e mutações (INSERT, UPDATE, DELETE transações)
- **Quando:** Imediato (latência crítica para aplicação)
- **Quem:** Sidecar, via SQL direto ao YugabyteDB
- **Consistência:** Strong (transações ACID)
- **Propósito:** World State — estado consultável do sistema

### 2. Sidecar → immuDB (Auditável)
- **O quê:** **Todos os eventos** (Block Headers, transações seladas, mudanças de estado)
- **Quando:** Assincronamente, via Streamer ou Event Sourcing
- **Quem:** Streamer (CDC do YugabyteDB) ou Sidecar (em caso de Streamer indisponível)
- **Consistência:** Eventually Consistent (append-only, com prova de inclusão)
- **Propósito:** Ledger — histórico imutável e verificável

### 3. Coordenação entre os Dois
- **YugabyteDB é o "Rei":** É a fonte de verdade operacional
- **immuDB é o "Notário":** Registra tudo em ordem, sem revogar (append-only)
- **Sidecar persiste em YugabyteDB primeiro;** Streamer captura e envia ao immuDB
- **Se Streamer cair:** SiP garante que o offset é persistido; ao recuperar, continua do ponto certo

### 4. Atomicidade da Escrita Dual
Para transações críticas (ex: Block Seal):

```sql
-- YugabyteDB (ACID Transaction)
BEGIN;
  INSERT INTO transactions (...) VALUES (...);
  INSERT INTO blocks (...) VALUES (...);
COMMIT;

-- Ao confirmar, o event é capturado pelo Streamer CDC
-- Streamer lê do WAL do YugabyteDB e envia:
{
  "transaction_id": "...",
  "block_height": "...",
  "merkle_proof": "...",
  "timestamp": "...",
  "signature": "..."
}

-- immuDB recebe via RabbitMQ e persiste:
SET yggdrasil:blocks:{height} {json_payload}
```

---

## Alternativas Consideradas

### Alternativa 1: Tudo para YugabyteDB
- **Prós:** Simplicidade, latência única
- **Contras:** Sem auditoria imutável, histórico deletável, não há Merkle Proof

### Alternativa 2: Tudo para immuDB
- **Prós:** Imutabilidade garantida, auditoria perfeita
- **Contras:** Latência crítica (immuDB é append-only, não permite queries complexas), sem World State
- **Inviável:** immuDB não substitui YugabyteDB para queries analíticas

### Alternativa 3: 2PC (Two-Phase Commit)
- **Prós:** Atomicidade garantida
- **Contras:** Complexidade operacional, risco de deadlock, latência P99 elevada
- **Rejeitada:** Yggdrasil prefere "Eventual Consistency com Prova" a "Strong Consistency com Bloqueio"

---

## Consequências

### Positivas
- **Auditoria:** Ledger imutável em immuDB prova o que foi feito
- **Performance:** Escrita no YugabyteDB é rápida (sem sincronização 2PC)
- **Escalabilidade:** Streamer CDC desacoplado permite recuperação de falhas
- **Verificabilidade:** Merkle Proofs podem ser reconstruídas a partir do Ledger

### Negativas
- **Complexidade:** Dois caminhos de escrita = dois pontos de falha
- **Lag:** immuDB fica X ms atrás do YugabyteDB (eventual consistency)
- **Re-implementação:** Requer Streamer robusto e SiP ativo
- **Operacional:** Requer monitoramento do lag entre YB e immuDB

### Riscos Mitigados
- **Se YugabyteDB falha:** Sidecar usa SiP (buffer em disco), retoma quando conecta
- **Se immuDB falha:** Streamer ativa SiP para offset, não reprocessa ao recuperar
- **Se Streamer cai:** CDC offsets em disco garantem que retoma correto, sem saltos

---

## Implementação

1. **Sidecar:** Continua escrevendo em YugabyteDB via SQL direto
2. **Streamer:** Implementa CDC (Debezium ou WAL-reader) para capturar todas as mudanças
3. **immuDB:** Recebe eventos assinados via RabbitMQ (fanout exchange)
4. **SiP:** Persistir LSN (Log Sequence Number) em `/var/lib/yggdrasil/sip/offsets/`
5. **Monitoramento:** Métrica `yggdrasil_ledger_sync_lag_blocks` alerta se lag > 10 blocos

---

## Conclusão

O Dual Write Path (YugabyteDB + immuDB) oferece o melhor custo-benefício:
- **Rapidez operacional** via YugabyteDB (World State)
- **Auditoria imutável** via immuDB (Ledger)
- **Desacoplamento** via Streamer CDC
- **Recuperação** via SiP

Esta é a arquitetura que melhor alinha com o modelo "Verifiable State Consensus" do Bifrost Chain.
