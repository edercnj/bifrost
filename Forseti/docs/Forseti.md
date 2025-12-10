# Forseti (Financial Settlement Engine)

**Nome Técnico:** `bifrost-forseti-worker`
**Tipo:** Background Worker / Backoffice Service
**Tech Stack:** Go 1.22, YugabyteDB (Yellowbrick), RabbitMQ

## 1. Visão Geral

O **Forseti** é o componente responsável pela **Consolidação Financeira e Liquidação** do Bifrost. Na mitologia nórdica, Forseti é o deus da justiça e da reconciliação; na nossa arquitetura, ele garante que "o que foi vendido" (Huginn) bata com "o que será pago" (Settlement).

Ele opera de forma **assíncrona e desacoplada** do fluxo transacional quente (Hot Path). Sua função é consumir os eventos de autorização, aplicar as regras comerciais (MDR, Antecipação, Prazos) e gerar a **Agenda de Recebíveis** (Payables).

## 2. Responsabilidades

1. **Ingestão de Vendas (Journal Consumer):** Ler o _Event Log_ do Huginn para capturar vendas aprovadas.
2. **Cálculo de Liquidação:** Aplicar taxas (MDR) e calcular a data de pagamento (D+1, D+30) conforme o arranjo do lojista.
3. **Gestão da Agenda (Payables):** Manter a tabela de lançamentos futuros (`forseti.settlement_entries`).
4. **Reconciliação e Fechamento:** Garantir a integridade financeira e gerar arquivos de remessa para CIP/Bancos.
5. **Isolamento:** Proteger o _Hot Path_ (Huginn) de queries pesadas de relatório/backoffice.

## 3. Arquitetura

O Forseti é um **Worker** que roda no Stamp de Processamento (Regional), consumindo dados do DB Regional, mas servindo interfaces para o Backoffice Global.

### 3.1 Diagrama de Contexto

```mermaid
graph LR
    Huginn[("Huginn<br/>(Transactional Core)")] -->|Escreve| YB_Hot[(YugabyteDB<br/>Schema: huginn)]

    subgraph "Forseti Domain"
        Forseti[("Forseti Worker")]
        YB_Cold[(YugabyteDB<br/>Schema: forseti)]
    end

    YB_Hot -->|CDC / Polling| Forseti
    Forseti -->|Upsert| YB_Cold

    Backoffice[("Backoffice UI")] -->|Query| YB_Cold
```

## 4. Fluxos Principais

### 4.1 Ciclo de Vida do Recebível

1. **Capture:** Huginn grava `AUTHORIZED` em `huginn.authorization_events`.
2. **Ingest:** Forseti detecta o evento (via Tailable Cursor ou Change Data Capture).
3. **Calculate:**
   - Busca regra comercial no `vanir` (Réplica Local).
   - `Net Amount = Gross Amount - (Gross * MDR)`.
   - `Pay Date = Transaction Date + Terms`.
4. **Persist:** Grava em `forseti.settlement_entries` com status `SCHEDULED`.
5. **Settle (D+N):** Job diário move de `SCHEDULED` para `PAID` após confirmação bancária.

## 5. Modelo de Dados (Schema: `forseti`)

O banco de dados é o **YugabyteDB Regional (bifrost_process)**, mas em um namespace isolado.

> **Why:** Separar `forseti` de `huginn` permite rodar relatórios pesados (Full Scan) no Financeiro sem degradar a performance de IOPS da Autorização.

| Tabela                       | Descrição                                                           |
| :--------------------------- | :------------------------------------------------------------------ |
| `settlement_entries`         | A "Agenda". Cada linha é uma perna de pagamento (ex: parcela 1/12). |
| `payment_batches`            | Agrupamento de pagamentos enviados ao banco (Remessa).              |
| `reconciliation_divergences` | Exceções onde Venda != Recebimento.                                 |

## 6. Configuração e Deploy

- **Scalability:** Horizontal baseada em lag de processamento (HPA na métrica de lag do CDC).
- **Resilience:** Idempotente. Processar o mesmo evento 2x não duplica o recebível (Upsert por `transaction_id`).

## 7. Dependências

- **Vanir (Catalog):** Precisa das regras comerciais (MDR, Plano de Recebimento) replicadas localmente.
- **Huginn (Transact):** Fonte dos eventos originais.
