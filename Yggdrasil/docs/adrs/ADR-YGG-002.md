# ADR-YGG-002: Streamer — Promover de Draft para Final com Escopo Reduzido

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Eder
**Compatibilidade:** Yggdrasil 3.0.0+
**Decisão Relacionada:** ADR-YGG-001, ADR-DATA-020

---

## Contexto

### Problema Arquitetural

A situação atual cria um círculo vicioso:

- **Sidecar** (status: **Final**) depende do **Streamer** para replicar eventos e capturar mudanças
- **Streamer** (status: **Draft**) está incompleto e experimental
- **Consequência:** Um componente "pronto para produção" depende de outro "não pronto"

### O Que o Streamer Tenta Fazer Hoje

Segundo `yggdrasil-streamer.md`, ele é um "Provedor de Integridade" que:

1. Captura mudanças via CDC (Change Data Capture)
2. Consulta o Ledger para obter **Merkle Paths** (Provas de Inclusão)
3. Propaga envelopes assinados via RabbitMQ
4. **Também** tenta fazer replicação cross-cell (re-homing, Scope Updates)

### O Problema

Combinar "CDC + Merkle Proof Generation + Cross-Cell Replication" é **muito ambicioso** para v1. Resulta em:
- Componente instável (Draft status)
- Escopo mal definido
- Acoplamento alto com YugabyteDB, RabbitMQ e immuDB simultaneamente
- Dificuldade em testar isoladamente

---

## Decisão

**Promover Streamer de Draft para Final, MAS com Escopo Reduzido para v1:**

### O Que o Streamer v1 DEVE Fazer (Final)
1. **CDC (Change Data Capture)**
   - Ler do WAL do YugabyteDB usando Debezium ou WAL-reader nativo
   - Manter offset (LSN) com SiP (Stand-in Processing)
   - Publicar eventos brutos (INSERT, UPDATE, DELETE) em RabbitMQ
   - **Público:** Todos os componentes Yggdrasil

2. **Event Signing**
   - Assinar eventos com a chave do Streamer (via Svalinn)
   - Anexar timestamp e proposer_id
   - Formato: Protobuf `VerifiableEvent`
   - **Público:** RabbitMQ fanout exchange `yggdrasil.replication.signed`

3. **SiP (Stand-in Processing)**
   - Persistir LSN em disco criptografado: `/var/lib/yggdrasil/sip/offsets/`
   - Detectar falhas de YugabyteDB e pausar ingestion
   - Recuperar do ponto correto ao reiniciar
   - **Público:** Interno (não expõe API)

### O Que o Streamer DEVE Deferir para v2 (Draft)
1. **Merkle Proof Generation**
   - ❌ Removido de v1 (complexo, requer latência baixa)
   - ✅ v2: Consultar immuDB para `GetInclusionProof(tx_id)`
   - **Razão:** Merkle Proofs devem ser validadas pelo Sidecar localmente, não é urgente para replicação

2. **Re-homing / Scope Updates**
   - ❌ Removido de v1 (fluxo complexo de snapshot + roteamento)
   - ✅ v2: Detectar mudança de `scope` e enviar snapshot completo
   - **Razão:** Replicação cross-Stamp é otimização futura

3. **Snapshot Mode (Bootstrap)**
   - ❌ Removido de v1 (fallback apenas se WAL expirado, caso raro)
   - ✅ v2: Implementar backfill automático se LSN fica inválido
   - **Razão:** SiP + alertas operacionais são suficientes para v1

---

## Alternativas Consideradas

### Alternativa 1: Manter Streamer como Draft (Status Quo)
- **Prós:** Não muda nada, sem risco
- **Contras:** Arquitetura instável (Final depende de Draft), impede progresso, confunde times

### Alternativa 2: Remover Streamer Inteiramente, Usar Debezium Standalone
- **Prós:** Menos código Yggdrasil, aproveita ferramenta battle-tested
- **Contras:** Perder assinatura criptográfica, adicionar dependência externa, menos controle

### Alternativa 3: Lançar Streamer "Final" Completo (Merkle + Re-homing)
- **Prós:** Solução completa, menos iterações futuras
- **Contras:** Atrasa v1, complexidade acumulada, risco de defeitos graves

### Alternativa Escolhida: Escopo Reduzido → Final
- **Prós:** Streamer fica estável e suportável; complexidade adiada para v2; Sidecar pode confiar nele
- **Contras:** Requer segunda iteração; menos "completo" mas mais confiável

---

## Consequências

### Positivas
- **Arquitetura consistente:** Final depende apenas de Final (Sidecar → Streamer → RabbitMQ)
- **Escopo claro:** Streamer v1 tem responsabilidade única (CDC + Signing)
- **Testabilidade:** Componente isolado, fácil de mockar, testar
- **Segurança:** Menos complexidade = menos bugs de segurança
- **Time:** Mais viável para uma equipe pequena implementar e manter

### Negativas
- **Merkle Proofs:** Sidecar não recebe provas de inclusão em v1 (ainda confia no Streamer)
- **Re-homing:** Scope Updates não automatizados, requer manual para v1
- **Snapshot:** Se WAL expirar, requer intervenção operacional
- **Roadmap:** Dois releases (v1 + v2) em vez de um (all-in-one)

### Mitigação
- **v1 Suficiente:** Replicação de eventos é funcional; Merkle Proofs são "nice-to-have"
- **Documented Limitations:** ADR menciona claramente quais features estão em v2
- **v2 Timeline:** Planejar para Q2 2026 (6 meses após v1)

---

## Implementação

### Streamer v1 — Escopo Fixo

```yaml
# yggdrasil-streamer/config.yaml
streamer:
  version: "1.0.0"
  status: "Final"
  capabilities:
    cdc_reader: true              # ✅ Implementado
    event_signer: true            # ✅ Implementado
    sip_engine: true              # ✅ Implementado
    merkle_proof_generator: false # ❌ v2
    scope_updater: false          # ❌ v2
    snapshot_mode: false          # ❌ v2
  dependencies:
    - yugabyte
    - rabbitmq
    - svalinn (assinatura)
```

### Configuração RabbitMQ

```bash
# Apenas fanout (replicação geral)
# Não: direct routing para re-homing
rabbitmqctl declare_exchange \
  -n /yggdrasil-internal \
  --user yggdrasil-core \
  yggdrasil.replication.fanout fanout
```

### SiP (Stand-in Processing)

```java
// Streamer.java
public class StreamerMain {
    void startCdc() {
        long savedLsn = loadLsnFromDisk();  // SiP
        long currentLsn = getYugabyteWalOffset();

        long startFrom = Math.max(savedLsn, currentLsn);
        debeziumEngine.start(startFrom);
    }

    void onChangeDetected(ChangeEvent event) {
        publishToRabbitMq(event);
        saveLsnToDisk(event.lsn);  // SiP checkpoint
    }
}
```

### Testes

```java
@Test
void cdc_capturesInsert_publishesSignedEvent() {
    // Arrange: Insert em YugabyteDB
    yugabyte.execute("INSERT INTO transactions ... VALUES ...");

    // Act: Aguardar CDC processar
    await().atMost(1, SECONDS).until(...);

    // Assert: Evento assinado no RabbitMQ
    VerifiableEvent event = rabbitmq.capture();
    assertThat(event.getSignature()).isNotEmpty();
}
```

---

## Documentação

Atualizar `yggdrasil-streamer.md`:

1. **Remove seções:**
   - "Estratégia de Re-homing"
   - "Snapshot Mode"
   - "Merkle Path Requests to Ledger"

2. **Mantém seções:**
   - "CDC Engine"
   - "Event Signing"
   - "SiP Fallback"
   - "Observability"

3. **Adiciona seção:**
   - "v2 Roadmap: Merkle Proofs, Re-homing, Snapshots"

---

## Conclusão

Promover Streamer a **Final** com **escopo reduzido** é a decisão mais pragmática:
- ✅ Resolve problema arquitetural (Final não depende de Draft)
- ✅ Mantém componente simples e confiável
- ✅ Abre caminho para Sidecar ser usado com segurança em produção
- ✅ Deixa espaço para evoluções futuras sem criar débito técnico

O Merkle Proof Generation é otimização, não requisito funcional para v1. Replicação de eventos já é suficiente para manter Sidecars sincronizados.
