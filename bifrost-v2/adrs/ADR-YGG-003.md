# ADR-YGG-003: Nomenclatura — Block vs MicroBlock

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Eder
**Compatibilidade:** Yggdrasil 3.0.0+ (Breaking Change em Documentação)
**Decisão Relacionada:** ARCHITECTURE-OVERVIEW, ADR-YGG-001

---

## Contexto

### Confusão Terminológica

Através da documentação do Yggdrasil, os termos **"Block"** e **"MicroBlock"** são usados de forma inconsistente:

1. **ARCHITECTURE-OVERVIEW (Seção 3.3):**
   - Define `MicroBlock` como "estrutura selada pelo Sidecar"
   - Contém `BlockHeight`, `MerkleRoot`, `Timestamp`, `ProposerSignature`
   - Produzido a cada 1 segundo ou 100 transações

2. **yggdrasil-sidecar.md (Seção 4):**
   - Menciona "Block #N selado"
   - Fala em "MemPool acumula para Bloco"
   - Usa "Block" como termo genérico

3. **Protobuf no código (Seção 8.1 da OVERVIEW):**
   - Define `message MicroBlock` com header criptográfico
   - Não há definição de `message Block`

### Pergunta Recorrente

**"Block" e "MicroBlock" são a mesma coisa ou coisas diferentes?"**

Resposta atualmente: Ambígua.

### Impacto

- **Developers confundem:** Qual é o "Bloco" que o Sidecar sela?
- **Arquitetura:** Dificulta explicação da cadeia Merkle (é uma árvore de MicroBlocks ou Blocks?)
- **Integração:** SDKs e documentação externa não sabem qual termo usar
- **Código:** Nomes de variável inconsistentes (`microBlock` vs `block` vs `sealedBlock`)

---

## Decisão

**Estabelecer Nomenclatura Clara e Imutável:**

### Definições Oficiais

#### 1. **MicroBlock** — Unidade Bruta do Sidecar
**O quê:** Batch de eventos/transações acumulados pelo Sidecar, ainda não selado.

- **Duração:** Até 1 segundo OU 100 transações
- **Estado:** Em construção (mutável)
- **Armazenamento:** MemPool (memória)
- **Exemplo:** "Received 47 transactions, waiting for timeout or batch full"
- **Estrutura (Código):**
  ```java
  record MicroBlock(
      List<Transaction> transactions,
      long accumulatedAt,
      int transactionCount
  ) {}
  ```

#### 2. **Block** — Unidade Selada pelo Controller
**O quê:** MicroBlock que foi processado e assinado pelo Controller, com Merkle Root e Signature.

- **Duração:** Final (imutável após criação)
- **Estado:** Sealed (criptograficamente assinado)
- **Armazenamento:** Disco local ou YugabyteDB
- **Exemplo:** "Block #1052 sealed with MerkleRoot=0x3f2a... and Signature=0xab9f..."
- **Estrutura (Código):**
  ```java
  record Block(
      long height,
      byte[] previousHash,
      byte[] merkleRoot,
      long timestamp,
      String proposerId,
      byte[] signature,
      List<Transaction> transactions  // opcional, conforme config
  ) {}
  ```

#### 3. **BlockHeader** — Metadados do Block no Ledger
**O quê:** Resumo criptográfico do Block, armazenado NO Ledger Global (immuDB).

- **Contenção:** Apenas metadados (sem transações)
- **Propósito:** Prova de existência e verificabilidade
- **Armazenamento:** immuDB (append-only)
- **Exemplo:** "BlockHeader(height=1052, merkleRoot=..., signature=...) committed to Ledger"
- **Estrutura (Código):**
  ```java
  record BlockHeader(
      long height,
      byte[] previousHash,
      byte[] merkleRoot,
      long timestamp,
      String proposerId,
      byte[] signature
  ) {}
  ```

### Cadeia de Transformação

```
MicroBlock (MemPool, mutável)
    ↓
[Batching Logic: 1s OR 100 tx]
    ↓
Block (Sealed, criptografado, imutável)
    ↓
[Split: Header + Data]
    ↓
BlockHeader (Enviado ao Ledger Global)
Data Block (Mantido localmente para Archive/Query)
```

### Nomenclatura nos Diferentes Contextos

| Contexto | Termo | Exemplo |
|----------|-------|---------|
| **Sidecar (MemPool)** | MicroBlock | `microBlocks.add(event)` |
| **Sidecar (Sealing)** | Block | `currentBlock.seal()` |
| **YugabyteDB (Armazenamento Local)** | Block | `INSERT INTO blocks (height, block_data) ...` |
| **immuDB (Ledger)** | BlockHeader | `BlockHeader(height, merkleRoot, sig)` |
| **Merkle Tree (Prova)** | Block Elements | "Block #1052 contains transaction X" |
| **Documentação (Genérico)** | Block | "The system produces N blocks per second" |
| **SDK / API** | Block | `getBlock(1052)` retorna `BlockData` |

---

## Alternativas Consideradas

### Alternativa 1: Usar Apenas "Block"
- **Prós:** Mais simples, menos terminologia
- **Contras:** Perde distinção entre batching (MemPool) e sealing (final)
- **Problema:** Como descrever a estrutura em evolução no MemPool?

### Alternativa 2: Usar "MicroBlock" e "MacroBlock"
- **Prós:** Hierarquia clara
- **Contras:** "MacroBlock" não é uma entidade real no sistema
- **Problema:** Confunde mais (o que é MacroBlock?)

### Alternativa 3: Usar "Batch" e "Block"
- **Prós:** Batch é termo universal (comum em sistemas distribuídos)
- **Contras:** Menos específico para domínio blockchain
- **Problema:** "Batch" pode significar muitas coisas (Batch de HTTP, Batch DB, etc.)

### Alternativa 4: Usar "Chunk" e "Block"
- **Prós:** Evita "Micro", que soa pejorativo
- **Contras:** "Chunk" é ainda menos específico
- **Problema:** Não alinha com terminologia blockchain padrão

### Alternativa Escolhida: MicroBlock + Block + BlockHeader
- **Prós:** Alinha com Bifrost Chain consensus, blockchain standard, desambígua perfeita
- **Contras:** Adiciona um termo (BlockHeader), mas justificável
- **Decisão:** Custo de aprendizado compensa pelo ganho de clareza

---

## Consequências

### Positivas
- **Clareza:** Cada termo tem significado único e imutável
- **Alinhamento:** Alinha com terminologia blockchain (Bitcoin, Ethereum também usam "Block" e "BlockHeader")
- **Código:** Nomes de variável e classe ficarão auto-explicativos
- **Documentação:** Toda a documentação usa termos corretos e consistentes
- **Integração:** SDKs externos e integrações sabem que "Block" = sealed + signed

### Negativas
- **Migração:** Documentação existente precisa ser corrigida (breaking change em docs)
- **Código:** Refatorar variáveis e tipos para usar nomes alinhados
- **Comunicação:** Educar time sobre novo vocabulário
- **Compatibilidade:** Código antigo com `"microblock"` em nomes precisa ser renomeado

### Impacto em Código

```java
// ❌ Antes (Ambíguo)
void handleMicroBlock(Block block) { ... }
Block sealBlock(List<Transaction> txs) { ... }

// ✅ Depois (Claro)
void handleMicroBlock(MicroBlock microBlock) { ... }
Block sealMicroBlock(MicroBlock microBlock) { ... }
BlockHeader publishBlockHeader(Block block) { ... }
```

---

## Implementação

### 1. Atualizar Documentação

**Arquivos afetados:**
- `ARCHITECTURE-OVERVIEW.md` (Seção 3.3)
- `yggdrasil-sidecar.md` (Seção 4)
- `yggdrasil-streamer.md` (Seção 2)
- `yggdrasil-controller.md` (Nova seção sobre Block Sealing)

**Mudanças:**
- Renomear `MicroBlock` → confirmada como unidade MemPool
- Renomear `Block` → confirmada como unidade selada
- Adicionar `BlockHeader` → confirmada como resumo no Ledger

### 2. Atualizar Protobuf

```protobuf
// ✅ Novo - Claro
syntax = "proto3";
package bifrost.yggdrasil.chain.v1;

message MicroBlock {
  repeated Transaction transactions = 1;
  int64 accumulated_at = 2;
  int32 transaction_count = 3;
}

message Block {
  uint64 height = 1;
  bytes previous_hash = 2;
  bytes merkle_root = 3;
  int64 timestamp = 4;
  string proposer_id = 5;
  bytes signature = 6;
  repeated Transaction transactions = 7;
}

message BlockHeader {
  uint64 height = 1;
  bytes previous_hash = 2;
  bytes merkle_root = 3;
  int64 timestamp = 4;
  string proposer_id = 5;
  bytes signature = 6;
  // NEM transaction data (header only)
}
```

### 3. Refatorar Código Java

```bash
# Buscar e renomear em todo o codebase:
find . -name "*.java" -exec sed -i 's/class Block {/class MicroBlock {/g' {} \;
find . -name "*.java" -exec sed -i 's/MicroBlock sealBlock/Block sealMicroBlock/g' {} \;
find . -name "*.java" -exec sed -i 's/blockHeight/currentHeight/g' {} \;  # evitar ambiguidade
```

### 4. Atualizar Enums e Constantes

```java
// ✅ Novo - Claro
enum BlockState {
    MICRO_ACCUMULATING,    // Acumulando no MemPool
    SEALED,                // Assinado, não é mais mutável
    PUBLISHED,             // Header enviado ao Ledger
    ARCHIVED               // Dados completos guardados
}
```

### 5. Testes

```java
@Test
void microBlock_batchesUpTo100Transactions_thenSeals() {
    var sidecar = new Sidecar();
    for (int i = 0; i < 100; i++) {
        sidecar.submitTransaction(txFixture.randomTransaction());
    }

    // Aguardar batching
    await().atMost(1, SECONDS).until(() -> sidecar.hasSealedBlock());

    // Verificar resultado
    Block sealedBlock = sidecar.getLastSealedBlock();
    assertThat(sealedBlock.getHeight()).isGreaterThan(0);
    assertThat(sealedBlock.getMerkleRoot()).isNotEmpty();
}
```

---

## Glossário Atualizado

```markdown
| Termo         | Definição                                                   | Contexto        |
|---------------|-------------------------------------------------------------|-----------------|
| MicroBlock    | Batch de transações em acumulação (MemPool)                 | Sidecar MemPool |
| Block         | MicroBlock selado, criptografado, imutável                  | Storage Local   |
| BlockHeader   | Resumo do Block (sem dados), publicado no Ledger            | immuDB Ledger   |
| BlockHeight   | Número sequencial do Block em uma cadeia local              | Metadata        |
| MerkleRoot    | Hash criptográfico da árvore de transações no Block         | Blockchain      |
| BlockSeal     | Ato de converter MicroBlock em Block (assinar)              | Operation       |
| Chain         | Cadeia de BlockHeaders no Ledger                            | Global State    |
| BlockData     | Block com transações completas (opcionalmente persistido)   | Storage         |
```

---

## Conclusão

Estabelecer nomenclatura clara (**MicroBlock → Block → BlockHeader**) resolve ambiguidade fundamental na arquitetura Yggdrasil.

Esta decisão:
- ✅ Alinha com blockchain standards
- ✅ Desambígua "Block" vs "MicroBlock"
- ✅ Explica o papel de BlockHeader no Ledger
- ✅ Facilita onboarding de novos desenvolvedores
- ✅ Melhora qualidade de código e documentação

É uma mudança de **nomenclatura apenas**, não de funcionalidade. O custo de migração é baixo (refatoração simples) e o benefício é alto (clareza permanente).
