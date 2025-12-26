# História de Usuário: Dragonfly Cache (L2)

**ID:** US-BIF-11
**TYPE:** Feature
**Epic:** Advanced Data & Security
**Componente:** `Infrastructure (Helm)`

---

## Descrição

Como **Engenheiro de Performance**,
Eu quero **deployar um cluster Dragonfly (Redis-compatible)**,
Para que **eu tenha uma camada de cache L2 de altíssima performance para aliviar o banco de dados**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Compatibilidade Redis

**Dado** que o Dragonfly está rodando
**Quando** conecto usando `redis-cli`
**Então** devo conseguir executar comandos padrão (`SET`, `GET`, `HSET`)
**E** a latência deve ser sub-milissegundo

### Cenário 2: Eviction Policy

**Dado** que o cache está cheio (Memory Limit atingido)
**Quando** insiro novos dados
**Então** o Dragonfly deve evictar chaves antigas baseadas em LRU (Least Recently Used)
**E** não deve travar ou dar OOM

### Cenário: Observabilidade

**Dado** que o Dragonfly está ativo
**Então** métricas de hit/miss ratio e uso de memória devem ser exportadas
**E** logs de slowlog devem ser monitorados

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Imagem:** `docker.dragonflydb.io/dragonflydb/dragonfly`.
2.  **Config:** `--cache_mode=true`, `--maxmemory=XGB`.
3.  **HA:** Replication (Master-Replica) se necessário, ou Sharding.

---

## Dependências

- Cluster K8s.

## Referências

- [Bifrost.md] Seção 2.2 - Configurações de Infraestrutura (Dragonfly)
