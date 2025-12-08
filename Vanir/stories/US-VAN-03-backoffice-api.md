# História de Usuário: API GraphQL de Backoffice

**ID:** US-VAN-03
**TYPE:** Feature
**Epic:** Core Master Data & Onboarding
**Componente:** `vanir-core`

---

## Descrição

Como **Desenvolvedor Frontend do Portal**,
Eu quero **uma API GraphQL flexível para consultar dados de Merchants**,
Para que **eu possa construir telas de gestão ricas sem fazer múltiplas chamadas de rede (Over-fetching/Under-fetching)**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Consulta Hierárquica

**Quando** eu faço uma query pedindo `merchant { id, stores { terminals { serial } } }`
**Então** o Vanir deve retornar a árvore completa de objetos em uma única resposta JSON

### Cenário 2: Paginação e Filtros

**Quando** eu peço a lista de Merchants filtrando por `status: ACTIVE` e paginando `first: 10`
**Então** o retorno deve conter apenas os 10 primeiros resultados ativos e o cursor para a próxima página

### Cenário: Observabilidade

**Dado** que a API GraphQL é consultada
**Então** logs de acesso devem registrar a query (sanitizada)
**E** métricas de latência e complexidade da query devem ser monitoradas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Framework:** Utilizar `gqlgen` (Go) ou similar.
2.  **Schema:** Definir tipos `Merchant`, `Store`, `Terminal` conforme Seção 3.3 do documento de arquitetura.
3.  **Segurança:** Proteger o endpoint `/query` com validação de Token OIDC e RBAC.

---

## Dependências

- Definição do Schema GraphQL.

## Referências

- [Vanir.md] Seção 2 (Stack Tecnológico)
