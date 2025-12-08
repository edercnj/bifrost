# História de Usuário: Transação Idempotente

**ID:** US-MUN-07
**TYPE:** Feature
**Epic:** Transaction Reliability
**Componente:** `muninn-sdk`

---

## Descrição

Como **Muninn SDK**,
Eu quero **enviar uma chave única para cada tentativa de pagamento**,
Para que **o backend não cobre o cliente duas vezes em caso de retentativa automática**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Geração de Chave

**Dado** que o usuário iniciou uma nova venda
**Quando** preparo a requisição `Authorize`
**Então** devo gerar um UUID v4 novo e atribuí-lo ao campo `idempotency_key`

### Cenário 2: Retry Seguro

**Dado** que a primeira tentativa falhou por Timeout (rede)
**Quando** o SDK faz o retry automático
**Então** devo reenviar a **mesma** `idempotency_key` gerada anteriormente

### Cenário: Observabilidade

**Dado** que um retry ocorre
**Então** logs devem confirmar o reuso da Idempotency Key
**E** métricas de taxa de retry devem ser enviadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Gerador:** UUID v4 criptograficamente seguro.
2.  **Persistência:** A chave deve sobreviver a reinícios do app se a transação estiver pendente.
3.  **ADR Compliance:** Seguir `ADR-MUNINN-08` (Idempotency Key).

---

## Dependências

- Nenhuma.

## Referências

- [ADR-MUNINN-08] Idempotency Key
