# História de Usuário: Validação de Contexto e Regras

**ID:** US-HUG-01
**TYPE:** Feature
**Epic:** Core Payment Engine
**Componente:** `huginn-core`

---

## Descrição

Como **Huginn Orchestrator**,
Eu quero **carregar e validar todo o contexto do pagamento (Merchant, Device, Limites) em uma única chamada**,
Para que **eu possa rejeitar transações inválidas em < 5ms e evitar chamadas desnecessárias à adquirente**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Contexto Válido

**Dado** uma requisição de autorização para o Merchant "M-100"
**Quando** chamo `Sidecar.GetPaymentContext("M-100")`
**Então** devo receber os dados cadastrais, feature flags e credenciais da adquirente
**E** prosseguir com o fluxo se o status for "ATIVO"

### Cenário 2: Merchant Bloqueado

**Dado** que o Merchant "M-100" está com status "BLOQUEADO" no Vanir
**Quando** valido o contexto retornado pelo Sidecar
**Então** devo rejeitar a transação imediatamente com erro `403 Forbidden`
**E** registrar o motivo "MERCHANT_BLOCKED"

### Cenário: Observabilidade

**Dado** que o contexto é validado
**Então** métricas de latência de validação devem ser coletadas
**E** logs devem registrar o motivo de rejeição (se houver)

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Performance:** A chamada ao Sidecar deve ser via gRPC Localhost (< 1ms).
2.  **Anti-Spoofing:** Validar se o `merchant_id` do Token bate com o da requisição.
3.  **ADR Compliance:** Seguir `ADR-HUGINN-03` (Aggregated Context).

---

## Dependências

- Yggdrasil Sidecar implementando `GetPaymentContext`.

## Referências

- [ADR-HUGINN-03] Aggregated Context
