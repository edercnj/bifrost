# Yggdrasil Cache (Dragonfly)

**Componente:** `bifrost-yggdrasil-cache`
**Tecnologia:** DragonflyDB (Redis Compatible)
**Tipo:** In-Memory Data Grid / Ephemeral Store

## 1. Visão Geral

O **Dragonfly** atua como a camada de dados "Quente" e volátil do Bifrost. Diferente do YugabyteDB (Store), que foca em consistência e durabilidade, o Dragonfly foca em **baixa latência e alto throughput**.

Ele é utilizado para:

1.  **Idempotência:** Deduplicação de requests em tempo real.
2.  **Rate Limiting:** Controle de vazão (Leaky Bucket/Token Bucket).
3.  **Locks Distribuídos:** Orquestração de concorrência (ex: impedir liquidação duplicada).
4.  **Cache de Leitura:** Offload de queries frequentes (ex: Tabela de BINs).

## 2. Governança de Keyspace

Para evitar colisões em um cluster compartilhado, adotamos o padrão: `service:domain:entity:id`.

| Prefixo       | Domínio | Exemplo                          | TTL Sugerido | Descrição                                  |
| :------------ | :------ | :------------------------------- | :----------- | :----------------------------------------- |
| `idempotency` | Cross   | `idempotency:550e8400-e29b-41d4` | 24h          | Chave de idempotência recebida do cliente. |
| `ratelimit`   | Gateway | `ratelimit:merchant:12345`       | 1s - 1h      | Contadores para Throttling.                |
| `session`     | Auth    | `session:token:abcdef`           | 15m          | Tokens de sessão de usuário/admin.         |
| `lock`        | Forseti | `lock:settlement:merch_123`      | < 10s        | Mutex para processos críticos.             |
| `cache`       | Vanir   | `cache:bin:401178`               | 1h           | Cache de dados estáticos (Master Data).    |

## 3. Padrões de Implementação

### 3.1 Distributed Lock (Redlock Pattern)

Utilizado para garantir que workers concorrentes não processem o mesmo recurso.

```go
// Exemplo Conceitual (Go)
mutex := dragonfly.NewMutex("lock:settlement:123")
if err := mutex.Lock(); err != nil {
    return ErrResourceLocked // Fail fast or Retry
}
defer mutex.Unlock()

// Processamento Crítico...
```

### 3.2 Idempotency Check

Antes de processar qualquer transação financeira:

1.  `SETNX idempotency:{uuid} "PROCESSING"`
2.  Se retornar `0` (False) -> Rejeitar (Duplicado) ou Esperar (Se estiver processando).
3.  Se `1` (True) -> Processar.
4.  Ao final: `SET idempotency:{uuid} "RESULT_JSON" EX 86400`

## 4. Configuração e Eviction

- **Max Memory Policy:** `volatile-lru`
  - _Comportamento:_ Se a memória encher, remove chaves que têm TTL definido (as menos usadas).
  - _Proteção:_ Chaves sem TTL (dados "persistentes" em memória) nunca são removidas automaticamente, gerando erro OOM se necessário. Isso força o desenvolvedor a sempre por TTL em dados efêmeros.
- **Snapshotting:** Desabilitado em produção (Alta performance). A durabilidade é garantida pelo YugabyteDB, o Dragonfly é reconstrutível.

## 5. Dependências

- Aplicação deve suportar protocolo **RESP3** (Redis 6+).
- Bibliotecas recomendadas: `go-redis/v9` (Go), `ioredis` (Node).
