# História de Usuário: Event Sourcing e Auditoria

**ID:** US-HUG-08
**TYPE:** Feature
**Epic:** High Availability & Resilience
**Componente:** `huginn-core`

---

## Descrição

Como **Auditor**,
Eu quero **que todas as mudanças de estado sejam registradas como eventos imutáveis**,
Para que **eu possa reconstruir o histórico exato de qualquer transação financeira**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Imutabilidade

**Dado** que uma transação foi aprovada
**Quando** o Huginn persiste o resultado
**Então** ele deve fazer um `INSERT` na tabela de eventos (Journal)
**E** NUNCA fazer um `UPDATE` em registros passados

### Cenário 2: Projeção de Estado

**Dado** uma lista de eventos (Created -> Authorized -> Captured)
**Quando** consulto o status atual
**Então** o sistema deve agregar os eventos e retornar o estado final "CAPTURED"

### Cenário: Observabilidade

**Dado** que eventos são persistidos
**Então** métricas de lag de escrita no journal devem ser coletadas
**E** logs de auditoria devem garantir a imutabilidade

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Schema:** Tabela `journal_events` particionada por data.
2.  **Sequenciamento:** Garantir ordem cronológica dos eventos.
3.  **ADR Compliance:** Seguir `ADR-HUGINN-04` (Event Sourcing).

---

## Dependências

- YugabyteDB configurado para alta ingestão de writes.

## Referências

- [ADR-HUGINN-04] Event Sourcing
