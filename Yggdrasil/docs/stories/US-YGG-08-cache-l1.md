# História de Usuário: Cache L1 para Consistência de Leitura

**ID:** US-YGG-08
**TYPE:** Feature
**Epic:** Performance & Smart Routing
**Componente:** `yggdrasil-sidecar`

---

## Descrição

Como **Desenvolvedor do Huginn**,
Eu quero **ler os dados que acabei de escrever sem latência de rede**,
Para que **eu possa garantir a consistência "Read-Your-Own-Writes" mesmo em um sistema distribuído eventual**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Leitura após Escrita (Cache Hit)

**Dado** que o Huginn publicou o evento `E1` (versão 1)
**Quando** ele solicita imediatamente `GetProjection`
**Então** o Sidecar deve retornar o estado contendo `E1` diretamente da memória (Cache L1)
**Sem** fazer query ao banco de dados

### Cenário 2: Invalidação/Atualização

**Dado** que o cache contém a versão 1
**Quando** o Huginn publica a versão 2
**Então** o Sidecar deve atualizar o cache local atomicamente com a versão 2
**Antes** de retornar o sucesso da escrita para a aplicação

### Cenário 3: Cache Miss

**Dado** que o dado não está na memória
**Quando** é feita uma leitura
**Então** o Sidecar deve buscar no YugabyteDB
**E** popular o cache com o resultado para leituras futuras (LRU policy)

### Cenário: Observabilidade

**Dado** que o cache é acessado
**Então** métricas de "cache_hit_ratio" devem ser coletadas
**E** logs devem registrar invalidações de cache

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Biblioteca:** Utilizar `Ristretto` (Go) ou similar para cache in-process de alta performance.
2.  **Política:** LRU (Least Recently Used) com TTL configurável (ex: 10 minutos).
3.  **Consistência:** O cache é populado na escrita (Write-Through/Write-Around otimizado).
4.  **ADR Compliance:** Seguir `ADR-YGGDRASIL-04`.

---

## Dependências

- US-YGG-01 (Proxy de Escrita).

## Referências

- [ADR-YGGDRASIL-04] Read-Your-Own-Writes via Sidecar Projector
