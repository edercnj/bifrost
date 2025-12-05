# História de Usuário: Blind Reversal (Cross-Cell)

**ID:** US-HUG-06
**TYPE:** Feature
**Epic:** High Availability & Resilience
**Componente:** `huginn-core`

---

## Descrição

Como **Huginn Orchestrator (Failover)**,
Eu quero **aceitar pedidos de estorno de uma Célula vizinha morta**,
Para que **o cliente não fique com o dinheiro preso se a infraestrutura principal falhar**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Validação de Token

**Dado** que recebo um request de estorno com header `x-failover-origin: UBC-01`
**Quando** verifico a assinatura criptográfica do Token original do SDK
**Então** devo aceitar a transação como legítima (Trust)
**E** processar o estorno mesmo sem ter o registro original no meu banco

### Cenário 2: Execução Cega

**Dado** que o token é válido
**Quando** envio o estorno para a Adquirente
**Então** devo usar os dados contidos no próprio token (PAN, Valor, NSU) para montar a mensagem ISO
**E** retornar sucesso ao cliente

### Cenário: Observabilidade

**Dado** que um estorno cego é executado
**Então** logs devem registrar a origem do failover (célula morta)
**E** métricas de "blind_reversals" devem ser incrementadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Criptografia:** Validação de assinatura assimétrica (ECDSA/RSA) do Token.
2.  **Stateless:** Não depender de consulta ao banco de dados (que pode estar fora).
3.  **ADR Compliance:** Seguir `ADR-HUGINN-07` (Blind Reversal).

---

## Dependências

- Token do SDK contendo todos os dados necessários para o estorno.

## Referências

- [ADR-HUGINN-07] Blind Reversal
