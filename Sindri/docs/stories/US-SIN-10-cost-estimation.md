# História de Usuário: Estimativa de Custos (Infracost)

**ID:** US-SIN-10
**TYPE:** Feature
**Epic:** Infrastructure Management & Governance
**Componente:** `sindri-api`

---

## Descrição

Como **FinOps**,
Eu quero **saber quanto um novo Stamp vai custar antes de provisioná-lo**,
Para que **eu possa aprovar ou rejeitar a solicitação baseado no budget**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Simulação de Custo

**Dado** uma intenção de criar um Stamp "Large" na AWS
**Quando** chamo a API de `DryRun` do Sindri
**Então** ele deve retornar uma estimativa mensal (ex: $5,000/mês) baseada nos recursos definidos

### Cenário 2: Bloqueio de Budget

**Dado** que o budget do projeto é $10k e já gastamos $9k
**Quando** tento criar um Stamp de $2k
**Então** o Sindri deve alertar sobre o estouro de orçamento (Soft Limit)

### Cenário: Observabilidade

**Dado** que uma estimativa de custo é gerada
**Então** logs devem registrar o valor estimado e o budget disponível
**E** métricas de "cost_forecast" devem ser atualizadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Ferramenta:** Infracost ou API de Pricing da Cloud.
2.  **Integração:** Webhook de validação.

---

## Dependências

- Definição de T-Shirt Sizing (US-SIN-05).

## Referências

- [Sindri.md] Seção 6.2 - Governança
