# História de Usuário: Idempotência e Deduplicação

**ID:** US-HUG-03
**TYPE:** Feature
**Epic:** Core Payment Engine
**Componente:** `huginn-core`

---

## Descrição

Como **Sistema Financeiro**,
Eu quero **garantir que uma mesma requisição de compra seja processada apenas uma vez**,
Para que **o cliente não seja cobrado em duplicidade se a internet falhar e ele tentar de novo**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Primeira Tentativa

**Dado** uma requisição com `Idempotency-Key: uuid-123`
**Quando** consulto o Sidecar e não encontro registro
**Então** devo processar a transação normalmente
**E** salvar o resultado associado a essa chave

### Cenário 2: Retry (Replay)

**Dado** que a chave `uuid-123` já foi processada com sucesso anteriormente
**Quando** recebo uma nova requisição com a mesma chave
**Então** devo retornar imediatamente o resultado salvo (ex: Aprovado)
**E** NÃO devo chamar a adquirente novamente

### Cenário: Observabilidade

**Dado** que a idempotência é verificada
**Então** métricas de cache hit/miss devem ser geradas
**E** logs devem indicar quando um replay ocorre

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Chave:** UUID v4 no header `X-Idempotency-Key`.
2.  **Storage:** O Sidecar deve gerenciar o armazenamento e lookup das chaves.
3.  **ADR Compliance:** Seguir `ADR-HUGINN-10` (Idempotência Estrita).

---

## Dependências

- Yggdrasil Sidecar com suporte a Key-Value lookup.

## Referências

- [ADR-HUGINN-10] Idempotência Estrita
