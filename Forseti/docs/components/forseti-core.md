---
id: forseti-core
title: Forseti Core (Settlement Engine)
type: Component-Architecture
version: 3.0.0
compatibility: ["forseti-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "Drools"]
domain: Finance-Core
owners: ["Bifrost Finance Team"]
status: Final
---

# Forseti Core (Settlement Engine)

**Forseti Core** é o motor de cálculo financeiro. Ele pega os dados brutos de transações (do Yggdrasil/Huginn) e calcula **O Que**, **Quanto** e **Quando** pagar.

## 1. Arquitetura Interna

Usa um motor de regras (Drools) para flexibilidade contratual.

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Forseti_Core ["Forseti Core (Engine)"]
        Consumer[Event Consumer]
        Pricing[Pricing Engine]
        LedgerMgr[Ledger Manager]

        Consumer -- "Tx Capturada" --> Pricing
        Pricing -- "Calcula Líquido" --> LedgerMgr
        LedgerMgr -- "Post Entry" --> DB[(YugabyteDB)]
    end
```

### 1.2 Lógica de Negócio

1. **Precificação (Net Settlement)**:

   - `Valor Bruto`: R$ 100,00
   - `MDR (2%)`: - R$ 2,00
   - `Taxa Antecipação`: - R$ 1,50
   - `Valor Líquido`: R$ 96,50

2. **Agendamento (Payment Schedule)**:
   - Se `D+1`: Data Pagamento = Amanhã.
   - Se Feriado: Próximo dia útil (lógica configurável por calendário).

---

## 2. Configuração

| Variável            | Tipo | Padrão | Descrição          |
| :------------------ | :--- | :----- | :----------------- |
| `CALENDAR_API_URL`  | URL  | -      | Fonte de Feriados  |
| `DROOLS_RULES_PATH` | Path | `/drl` | Arquivos de Regras |

---

## 3. Observabilidade

| Nome da Métrica          | Tipo    | Descrição                   |
| :----------------------- | :------ | :-------------------------- |
| `forseti_settled_amount` | Counter | Volume financeiro calculado |
| `forseti_pricing_errors` | Counter | Falhas de contrato/regra    |
