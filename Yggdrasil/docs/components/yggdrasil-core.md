---
id: yggdrasil-core
title: Yggdrasil Core (Ledger Protocol)
type: Component-Architecture
version: 3.0.0
compatibility: ["yggdrasil-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.17.x", "immuDB 1.5.0", "Merkle Trees"] # <!-- FIXED: Go 1.22 → Java 21/Quarkus -->
domain: DataPlane-Core
owners: ["Bifrost Data Team"]
status: Final
---

# Yggdrasil Core (Ledger Protocol)

**Yggdrasil Core** define o protocolo de armazenamento imutável. Ele não é
apenas um banco de dados, mas um **Ledger Criptográfico** onde cada transação é
encadeada e assinada.

## 1. Arquitetura Interna

O Ledger é baseado em uma **Sparse Merkle Tree (SMT)** para permitir provas de
inclusão eficientes.

### 1.1 Estrutura de Bloco

Cada "transação" no banco é envolvida em um Bloco.

```protobuf
message Block {
  uint64 height = 1;
  bytes prev_hash = 2; // Hash do bloco anterior (Blockchain-like)
  int64 timestamp = 3;
  bytes producer_signature = 4; // Assinado pelo Sidecar

  repeated Transaction transactions = 5;
}
```

### 1.2 Regras de Integridade

1. **Append-Only**: Registros nunca são atualizados (UPDATE) ou deletados
   (DELETE). Mudanças são novos eventos.
2. **Verificabilidade**: O Root Hash da árvore Merkle é publicado periodicamente
   no Muninn, permitindo que clientes verifiquem se seus dados estão no Ledger.

---

## 2. Algoritmos

### 2.1 Verificação Merkle

Clientes podem solicitar uma prova de que a transação `Tx123` está no bloco
`BLK-5`.
O Core retorna o caminho de hashes (audit path) que permite recalcular o Root.

---

## 3. Configuração

| Variável      | Tipo | Padrão         | Descrição                  |
| :------------ | :--- | :------------- | :------------------------- |
| `LEDGER_PATH` | Path | `/var/lib/ygg` | Armazenamento físico       |
| `SYNC_MODE`   | Enum | `FSYNC`        | Durabilidade (FSYNC/ASYNC) |

---

## 4. Observabilidade

| Nome da Métrica            | Tipo      | Descrição               |
| :------------------------- | :-------- | :---------------------- |
| `ledger_height`            | Gauge     | Número total de blocos  |
| `ledger_commit_latency_ms` | Histogram | Tempo de fsync no disco |
