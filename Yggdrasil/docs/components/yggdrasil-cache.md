---
id: yggdrasil-cache
title: Yggdrasil Cache (In-Memory Data Grid)
type: Component-Architecture
version: 3.0.0
compatibility: ["yggdrasil-v3.0"]
tech_stack: ["DragonflyDB 1.21.1", "Caffeine 3.1.8", "RESP3 Protocol"]
domain: DataPlane-Cache
owners: ["Bifrost Data Team"]
status: Final
---

<!-- REFACTORED: Added missing frontmatter -->

# Yggdrasil Cache (In-Memory Data Grid)

**Nome Técnico:** `yggdrasil-cache`
**Tipo:** Infrastructure / Compliance Accelerator
**Tech Stack:** DragonflyDB 1.21.1 (Redis Compatible), Caffeine 3.1.8 (Sidecar
Local Cache) <!-- FIXED: Otter → Caffeine -->

## 1. Visão Geral

O **Yggdrasil Cache** é a camada de dados em memória do Bifrost, projetada para
**velocidade extrema** e **alta vazão**. Enquanto o _Store_ (YugabyteDB) garante
a persistência e a "Fonte da Verdade", o _Cache_ fornece acesso sub-milissegundo
a dados quentes e controle de concorrência distribuída.

Ele opera sob o princípio de **Sharp Edges**: dados em memória são voláteis e
devem ter tempo de vida (TTL) definido. O cache não é um banco de dados durável.

## 2. Responsabilidades

1. **Aceleração de Leitura (Read-Through/Aside):** Prover dados mestres
   (Merchants, BINs, Terminals) com latência < 1ms, protegendo o banco de dados
   (Thundering Herd).
2. **Aceleração de Conformidade (Merkle Offloading):** Armazenar pares
   pré-validados `{Dado + Prova}` para economizar CPU no Sidecar.
3. **Controle de Concorrência (Locking):** Gerenciar Distributed Locks (Redlock)
   para garantir exclusividade em processos críticos (ex: Liquidação).
4. **Controle de Vazão (Rate Limiting):** Armazenar contadores atômicos para
   algoritmos de Token Bucket / Leaky Bucket (Gateway).
5. **Idempotência Efêmera:** Armazenar chaves de deduplicação de curto prazo
   (24h) para rejeição rápida de replays.

## 3. Arquitetura Interna e Deployment

A infraestrutura é baseada em **DragonflyDB**, um store compatível com Redis mas
arquitetado para arquitetura _shared-nothing_ e multi-threading, capaz de lidar
com milhões de QPS por nó.

### 3.1 Topologia

- **Deployment:** StatefulSet no Kubernetes (Regional).
- **Réplicas:** Configuração Primary-Replica para Alta Disponibilidade (failover
  automático).
- **Sharding:** Não utilizado (Dragonfly escala verticalmente muito bem; um nó
  suporta TBs de RAM).

### 3.2 Diagrama de Rede

```mermaid
graph TD
    App[Sidecar / App] -->|TCP 6379 RESP3| LB[Service: ygg-cache-endpoint]
    LB -->|Read/Write| Primary[Dragonfly Primary]
    LB -->|Read-Only| Replica[Dragonfly Replica]

    Primary -->|Async Replication| Replica
```

| Porta    | Protocolo | Origem   | Destino     | Descrição                                         |
| :------- | :-------- | :------- | :---------- | :------------------------------------------------ |
| **6379** | TCP/RESP  | Sidecars | `dragonfly` | Endpoint principal de dados.                      |
| **9121** | HTTP      | Prometh. | `metrics`   | Export de métricas Prometheus (compatível Redis). |

## 4. Governança de Namespaces (Keyspaces)

Diferente do SQL (Schemas), Redis é um namespace plano. Para manter a sanidade,
impomos uma **Governança Estrita de Prefixos**.

**Padrão de Chave:** `domain:entity:id:suffix`

### 4.1 Namespaces Reservados

| Prefixo       | Domínio (Owner) | Exemplo Chave             | Estrutura (Type) | TTL Típico | Descrição                          |
| :------------ | :-------------- | :------------------------ | :--------------- | :--------- | :--------------------------------- |
| `vanir`       | Master Data     | `vanir:merchant:uuid`     | Hash             | 1h - 24h   | Dados cadastrais cacheados do SQL. |
| `idempotency` | Transactional   | `idempotency:550e8400...` | String           | 24h        | Trava de deduplicação.             |
| `ratelimit`   | Gateway         | `ratelimit:mid:12345`     | Hash/Counter     | 1s - 1h    | Contadores de vazão.               |
| `lock`        | Kernel          | `lock:settlement:job_123` | String           | < 10s      | Mutex distribuído (Redlock).       |
| `session`     | Security        | `session:token:jwt_sig`   | String           | 15m        | Blacklist ou Sessão Stateful.      |
| `feature`     | Operations      | `feature:flag:dark_mode`  | String           | 5m         | Feature Flags globais.             |
| `proof`       | Compliance      | `proof:merkle:tx_123`     | Protobuf         | 1h         | Merkle Path pré-calculado.         |

## 5. Mapeamento Store-to-Memory (Projection Patterns)

Como transformamos uma linha SQL complexa em uma estrutura Redis eficiente?

### 5.1 Pattern: Entity Projection (Hash)

Usado para cachear entidades como `vanir.merchants`. Não cacheamos colunas
inúteis, apenas o necessário para o Hot Path.

- **SQL Source:** `SELECT merchant_id, status, risk_profile FROM vanir.merchants
  WHERE id = ?`
- **Redis Target:** `HMSET vanir:merchant:{id}`
  - `s` (status): "ACTIVE"
  - `r` (risk): "HIGH"
  - `v` (version): "123"
  - `mh` (merkle_hash): "0xAB7..." (Hash do objeto para validação rápida)
  - `mp` (merkle_proof): "0x..." (Prova de inclusão binária)

**Impacto de memória e rede (Merkle Proofs):**

- Os campos `mh` e `mp` são **opcionais** e só devem ser usados em hot paths
  onde o ganho de CPU com _Merkle Offloading_ compensa o custo extra de memória
  e tráfego de rede.
- Para uma árvore com ~1M folhas, um `mp` típico contém ~20 hashes de 32 bytes
  cada (≈ 640 bytes por prova). Em cenários de alto QPS, armazenar provas
  completas em cada hash pode aumentar de forma relevante:
  - o **uso de memória** do Dragonfly (mais bytes por entrada de cache); e
  - o **tráfego de rede** entre Sidecar ↔ Cache (mais bytes por GET/SET).

**Diretrizes:**

- Para entidades muito quentes, prefira:
  - armazenar a prova em uma chave dedicada (`proof:merkle:{id}`) e
    referenciá‑la no hash (`mh`), evitando duplicar o mesmo caminho Merkle em
    milhares de chaves; ou
  - manter apenas `mh` no hash e reconstruir/obter `mp` sob demanda quando o
    trade‑off de latência permitir.
- Sempre **dimensionar** o uso de `mp` levando em conta:
  - tamanho médio da prova (bytes);
  - número estimado de chaves com `mp`; e
  - QPS esperado de leitura/escrita.
- Quando as provas forem grandes, o produtor deve considerar **compactação** do
  payload (ex.: Protobuf + LZ4/gzip) e/ou **reutilização/batching** de provas
  compartilhadas, em vez de gravar cópias idênticas de `mp` em múltiplas chaves.

### 5.2 Pattern: Index Projection (Set)

Usado para buscar IDs a partir de um atributo secundário (Lookup).

- **SQL Source:** `SELECT merchant_id FROM vanir.merchants WHERE document = ?`
- **Redis Target:** `SET vanir:lookup:doc:{cnpj} "{uuid}"`

## 6. Políticas de Eviction e TTL

A memória é finita. O cache deve se proteger.

### 6.1 Política Global (Maxmemory)

- **Policy:** `volatile-lru`
- **Comportamento:** Se a memória encher, o Dragonfly removerá as chaves **que
  possuem TTL**, começando pelas menos usadas recentemente (LRU).
- **Segurança:** Chaves sem TTL (persistentes) _nunca_ são removidas. Se o cache
  encher de chaves persistentes, novas escritas falham (OOM Protection),
  forçando o desenvolvedor a corrigir o bug de memory leak.

### 6.2 Estratégias de TTL

1. **Jittering:** Nunca usar TTL fixo (ex: 3600s). Adicionar variação aleatória
   (+/- 10%) para evitar _Cache Stampede_ (todos expirando juntos).
2. **Grace Period:** O Sidecar pode servir um dado expirado (Soft TTL) enquanto
   busca o novo no fundo (Background Refresh), se configurado.

## 7. Observabilidade

Métricas vitais monitoradas pelo Prometheus.

| Métrica                    | Alerta (Threshold) | Ação                                     |
| :------------------------- | :----------------- | :--------------------------------------- |
| `redis_memory_used_bytes`  | > 80% Max          | Escalar verticalmente ou revisar TTLs.   |
| `redis_evicted_keys_total` | Spike > 100/s      | Memória sob pressão. Risco de Thrashing. |
| `redis_connected_clients`  | > 5000             | Vazamento de conexões no Sidecar.        |
| `redis_cache_hit_ratio`    | < 85%              | Cache ineficiente ou TTL muito curto.    |

## 8. Governança e Operação

- **Backup:** Desabilitado (RDB/AOF off). Cache é efêmero. Se o Dragonfly
  reiniciar, o Sidecar re-popula os dados do Store (Cold Start).
- **Segurança:** Acesso restrito via Network Policy (apenas Sidecars podem falar
  na porta 6379).
- **Versionamento:** Alteração de estrutura de Hash exige mudança no prefixo da
  chave (ex: `v2:merchant:id`) para evitar incompatibilidade de schema durante
  deploy.
