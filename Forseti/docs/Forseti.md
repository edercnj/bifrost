---
id: forseti-system
title: Forseti (Financial Settlement Engine)
type: System-Architecture
version: 3.0.0
status: Final
owner: Bifrost Payments Team
---

## 1. Visão Geral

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

### 4.1 Ciclo de Vida do Recebível (The Ledger Way)

O Forseti não apenas "calcula datas", ele realiza a contabilidade completa da transação.

1.  **Ingestão (Huginn -> Forseti):**

    - Evento `AUTHORIZED` recebido.
    - Criação de `ledger_transaction` (Tipo: `CAPTURE`).
    - **Lançamento Contábil (Ex: R$ 100,00 Venda):**
      - `DEBIT` Checking Account (Ativo) ....... 100,00
      - `CREDIT` Merchant Payable (Passivo) ..... 100,00

2.  **Rating (Cálculo de Taxas):**

    - Localiza `fee_profile` (Ex: MDR 2%).
    - Criação de `ledger_transaction` (Tipo: `FEE_APPLICATION`).
    - **Lançamento Contábil (Ex: R$ 2,00 MDR):**
      - `DEBIT` Merchant Payable (Passivo) ..... 2,00 (Reduz a dívida com o lojista)
      - `CREDIT` MDR Revenue (Receita) .......... 2,00

3.  **Scheduling (Agendamento):**

    - Define a data de pagamento (`payable_date`) baseado na regra (D+1, D+30).
    - Atualiza/Cria registro na tabela de projeção `settlement_entries` para visualização do usuário.

4.  **Clearing (Confirmação da Bandeira):**

    - Arquivo da Visa chega (`clearing_batches`).
    - Match com a transação original.
    - Confirma que o dinheiro realmente vai entrar.

5.  **Liquidação (Pagamento ao Lojista):**
    - No dia D+N, gera arquivo CNAB para o Banco.
    - Criação de `ledger_transaction` (Tipo: `PAYOUT`).
    - **Lançamento Contábil (Ex: R$ 98,00 Líquido):**
      - `DEBIT` Merchant Payable (Passivo) ..... 98,00 (Zera a dívida)
      - `CREDIT` Bank Reserve (Ativo) ........... 98,00 (Dinheiro sai da conta)

## 5. Modelo de Dados (Schema: `forseti`)

O banco de dados é o **YugabyteDB Regional**, desenhado para integridade financeira e double-entry bookkeeping.

| Tabela                    | Descrição                                                                                                       |
| :------------------------ | :-------------------------------------------------------------------------------------------------------------- |
| **`fee_profiles`**        | **Motor de Regras:** Define MDR e Antecipação por MCC, Bandeira e Lojista.                                      |
| **`clearing_batches`**    | **Ingestão de Arquivos:** Metadados dos arquivos recebidos das bandeiras (IPM/BaseII).                          |
| **`ledger_accounts`**     | **Plano de Contas:** Cadastro de contas contábeis (Ativo, Passivo, Receita).                                    |
| **`ledger_transactions`** | **Diário:** Header de cada evento financeiro (Audit Trail imutável).                                            |
| **`ledger_postings`**     | **Razão:** Os débitos e créditos individuais que compõem uma transação. A soma por TransactionID deve ser zero. |
| **`settlement_entries`**  | **Agenda:** View materializada operacional para consulta rápida de "O que vou receber hoje?".                   |

> **Nota de Integridade:** O `ledger_postings` é a fonte da verdade. O `settlement_entries` é apenas uma projeção para facilitar a vida do Frontend/API.

## 6. Configuração e Deploy

- **Scalability:** Workers de Ingestão (Kafka/CDC) escalam horizontalmente.
- **Precision:** Todos os campos monetários são `BIGINT` (centavos/milesimos) para evitar erros de ponto flutuante.
- **Idempotency:** Chaves de Idempotência baseadas no `event_id` do Huginn garantem que taxas não sejam cobradas duas vezes.

## 7. Dependências

- **Vanir (Master Data):** Necessário para validar MCCs, Bandeiras e AIDs durante o processamento das regras.
- **Huginn (Transactional):** Fonte dos eventos de autorização.
- **Bancos/CIP:** Para envio dos arquivos de liquidação (Payout).
