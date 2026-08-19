---
id: SPEC-043
title: "Módulo de Liquidação e Conciliação (Reporting Plane)"
phase: 4
services: [tools]
depends_on: [SPEC-040]
status: future
sources:
  - v1/Forseti/docs/ARCHITECTURE-OVERVIEW.md
  - v1/Forseti/docs/components/forseti-core.md
  - v1/Forseti/docs/components/forseti-controller.md
  - v1/Forseti/docs/components/forseti-api.md
v2_refs:
  - v2/services/huginn.md
  - v2/02-padroes-globais.md
---

# SPEC-043 — Módulo de Liquidação e Conciliação (Reporting Plane)

> **Aviso de escopo arquitetural:** esta spec **não ressuscita o serviço Forseti**. O v2 (release 5.2.0 do SAD) removeu deliberadamente settlement do gateway — o Huginn é gateway puro, sem estado `SETTLED` (nota da [§2.1](../../v2/services/huginn.md)). O que se propõe aqui é transformar as **capacidades documentais** do extinto Forseti (conciliação vendido×pago, CNAB 240/400, ISO 20022, agenda de recebíveis) em um **módulo satélite do Reporting Plane** no Stamp-MGMT, com **zero dependência no hot path**. A eventual promoção deste módulo a serviço próprio será objeto de uma ADR quando (e se) for priorizada — por isso o `status: future`.

## 1. Objetivo

Especificar um módulo de **conciliação e visão de liquidação** que consome os eventos `payment_events` do Kafka Global no Stamp-MGMT, cruza o que foi **vendido** (CONFIRMED/REFUNDED no gateway) com o que foi **pago** pelas adquirentes (arquivos CNAB 240/400 e extratos ISO 20022), gera a agenda de recebíveis dos merchants e relatórios de divergência. Roda inteiramente sobre o PostgreSQL Reporting — nunca sobre os bancos das Cells.

## 2. Valor de Negócio

- **Problema:** o Bifrost confirma transações mas é cego ao pós-venda: não sabe se a adquirente pagou o merchant, quanto, quando, nem se os valores batem. Divergências (transação confirmada não liquidada, valor pago diferente do esperado, chargeback) só aparecem quando o merchant reclama.
- **Beneficiários:** time financeiro (conciliação diária automatizada), merchants (agenda de recebíveis consultável), operação (divergências viram fila trabalhável, não incidente), auditoria (trilha vendido×pago).
- **Métrica de sucesso:** ≥ 99,5% das transações CONFIRMED conciliadas automaticamente contra arquivos de adquirente em D+1 do arquivo; divergências abertas com valor e causa classificada em < 24h.

## 3. Escopo

- **Ingestão de eventos transacionais:** consumer Kafka (3.7 KRaft) dos tópicos `bifrost.transactions.*` (outbox do Huginn), materializando no PostgreSQL Reporting uma projeção `settled_view` por transação (idempotente por `idempotency_key`, tolerante a reordenação e aos novos estados das SPEC-041/042).
- **Ingestão de arquivos de adquirente:** parsers de **CNAB 240** (preferencial, FEBRABAN) e **CNAB 400** (legado), além de **ISO 20022** (`camt.052/053` para extratos, `pain.002` para status) — arquivos depositados via SFTP/upload em object storage do Stamp-MGMT e registrados como `recon_batch`.
- **Motor de conciliação vendido×pago:** matching por chave composta (NSU adquirente / RRN / data / valor), com classificação de resultado: `MATCHED`, `AMOUNT_MISMATCH`, `MISSING_EXTERNAL` (vendido e não pago), `MISSING_INTERNAL` (pago e não vendido — "transação fantasma"), `DUPLICATE`.
- **Agenda de recebíveis:** cálculo de D+N por adquirente/produto/parcela (regras cadastradas no módulo, versionadas), com visão consolidada por merchant/data (`receivables_schedule`) e baixa automática quando o arquivo confirma o pagamento.
- **Relatórios de divergência:** fila operacional (API REST + export CSV) com aging, valor em aberto e resolução manual auditada.
- **Operação como módulo do Reporting Plane (Stamp-MGMT):** jobs batch (Quarkus `@Scheduled`) com lock distribuído e checkpointing por chunk (herança do desenho do `forseti-controller`), reprocessamento idempotente de arquivo (checksum do arquivo já processado é ignorado).

## 4. Fora de Escopo

- **Liquidação ativa (payout):** geração de remessa CNAB para pagar merchants, antecipação de recebíveis, split de facilitador e ledger double-entry completo — capacidades do extinto Forseti que **não** entram; exigiriam o módulo virar serviço financeiro regulado (ADR futura).
- **Chargeback/disputas como workflow:** apenas a *detecção* via arquivo entra (classificada como divergência); a gestão da disputa fica fora.
- **Clearing de bandeira (IPM/BaseII):** somente arquivos de **adquirente**; o Bifrost não participa do clearing de bandeira.
- **Qualquer acoplamento ao hot path:** nenhuma chamada síncrona do Huginn a este módulo, nunca.

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-040 | Fluxo transacional homologado gera os eventos que alimentam a projeção (inclusive em ambiente de teste, via simulador) |
| Serviço/Infra v2 | Kafka Global (KRaft) | Consumo de `bifrost.transactions.*` — única interface com o plano transacional |
| Serviço/Infra v2 | PostgreSQL Reporting (Stamp-MGMT) | Storage do módulo (projeções, batches, divergências) |
| Serviço/Infra v2 | [Vanir](../../v2/services/vanir.md) | Cadastro de merchants/adquirentes para enriquecimento das projeções |
| Serviço/Infra v2 | Object storage do Stamp-MGMT | Guarda dos arquivos brutos (CNAB/ISO 20022) para auditoria e replay |

## 6. Arquitetura e Design

```mermaid
flowchart TD
    subgraph Cells["Cells (hot path — intocado)"]
        HUG["Huginn\npayment_events (outbox)"]
    end
    HUG -- "bifrost.transactions.*" --> KAFKA[("Kafka Global\nKRaft")]

    subgraph MGMT["Stamp-MGMT — Reporting Plane"]
        ING["Ingest Consumer\n(projeção settled_view)"]
        FILES["File Ingester\nCNAB 240/400, ISO 20022"]
        MATCH["Recon Engine\n(vendido × pago)"]
        SCHED["Agenda D+N\nreceivables_schedule"]
        API["Recon API (REST)\nrelatórios + fila de divergência"]
        PGR[("PostgreSQL Reporting\n(16, particionado)")]
        OBJ[("Object storage\narquivos brutos")]
    end

    KAFKA --> ING --> PGR
    OBJ --> FILES --> PGR
    PGR --> MATCH --> PGR
    ING --> SCHED --> PGR
    PGR --> API
```

Decisões de design:

- **Read-only em relação ao transacional:** a fonte de verdade do que foi vendido é o log `payment_events`; o módulo só projeta e cruza — nunca escreve de volta nas Cells.
- **Herança seletiva do Forseti:** ficam o motor de matching (fluxo de reconciliação diária), o desenho de jobs com lock/checkpoint e a disciplina de idempotência por arquivo; caem YugabyteDB→PostgreSQL 16, RabbitMQ→Kafka, gRPC→REST, MinIO→object storage gerenciado do Stamp-MGMT.
- **Divergência é dado de primeira classe:** cada mismatch vira registro com ciclo de vida (`OPEN → INVESTIGATING → RESOLVED/WRITTEN_OFF`), nunca log perdido.

## 7. Contratos

- **REST (interno/backoffice, mTLS):**
  - `GET /api/v1/recon/batches` / `GET /api/v1/recon/batches/{id}` — status de processamento de arquivos;
  - `GET /api/v1/recon/divergences?status=&acquirer=&aging=` — fila de divergências; `PUT /api/v1/recon/divergences/{id}` — resolução manual (auditada);
  - `GET /api/v1/receivables/{merchant_id}?from=&to=` — agenda de recebíveis consolidada (bruto, taxas estimadas, líquido, status).
- **Eventos Kafka:**
  - consome `bifrost.transactions.*` (key = `idempotency_key`);
  - publica `bifrost.recon.divergences` (key = `divergence_id`, payload: transação, batch, tipo, valores interno/externo) para alertas e integrações.
- **ISO 8583:** N/A — o módulo opera pós-transação; os identificadores de matching (`nsu_acquirer`, `nsu_terminal`, `authorization_code`, `amount`) já vêm materializados nos eventos do Huginn (DE11/DE37/DE38/DE4 de origem).

## 8. Modelo de Dados

PostgreSQL 16 (Reporting), particionamento mensal por data-base:

| Tabela | Conteúdo | Retenção |
| :-- | :-- | :-- |
| `settled_view` | Projeção por transação (status final, valores, adquirente, merchant, NSUs) | 13 meses online, archive após |
| `recon_batch` | Arquivo ingerido (adquirente, tipo CNAB/ISO 20022, checksum, contadores, status) | 5 anos (referência ao bruto no object storage) |
| `recon_record` | Linha do arquivo normalizada (NSU, valor, data prevista/paga) | 13 meses |
| `recon_result` | Resultado do matching por transação (`MATCHED`, `AMOUNT_MISMATCH`, …) | 5 anos |
| `divergence` | Divergência com ciclo de vida, responsável e resolução | 5 anos |
| `receivables_schedule` | Agenda D+N por merchant/data/adquirente (bruto/líquido/status) | 13 meses |

Consumo Kafka com offset commit pós-persistência; unicidade por `(idempotency_key)` na projeção garante reprocessamento seguro.

## 9. Requisitos Não-Funcionais

Herdar [padrões globais](../../v2/02-padroes-globais.md). Deltas:

- **Isolamento absoluto do hot path:** indisponibilidade total do módulo não afeta autorização (garantido por consumir apenas Kafka).
- Lag de projeção < 60s (p95); arquivo de adquirente processado e conciliado em < 30 min após disponível.
- Throughput de matching: ≥ 1M registros/hora por job (checkpointing a cada 10k).

## 10. Segurança

- Sem dados PCI: arquivos de adquirente trazem PAN truncado; a projeção usa `pan_token`/NSUs — nenhum PAN completo no Reporting Plane.
- LGPD: dados financeiros de merchant com retenção de 5 anos (obrigação legal), acesso via RBAC (`recon:reader`, `recon:operator`, `recon:resolver` — resolução manual exige justificativa e fica auditada).
- Arquivos brutos íntegros: checksum SHA-256 registrado no `recon_batch`; bucket com versionamento e escrita append-only.
- SFTP de adquirentes com credenciais no Vault (padrão herdado do desenho do Forseti/Mimir controllers); mTLS na API interna (referenciar SPEC-004).

## 11. Observabilidade

- Métricas: `recon_ingest_lag_seconds`, `recon_batch_processed_total{acquirer, type, result}`, `recon_match_rate{acquirer}` (alerta se < 99% em 24h), `recon_divergence_open_total{type}` e `recon_divergence_open_amount_cents` (alerta P1 se crescente por 48h), `recon_receivables_pending_amount_cents`, `recon_job_failure_total`.
- Dashboard "Vendido × Pago": funil por adquirente/dia, aging de divergências, agenda consolidada.
- Alerta de "transação fantasma" (`MISSING_INTERNAL`) sempre P1 — pode indicar perda de evento no pipeline.

## 12. Critérios de Aceite

```gherkin
Cenário: Conciliação automática de transação paga
  Dado uma transação CONFIRMED projetada na settled_view com nsu_acquirer "123456"
  E um arquivo CNAB 240 da adquirente contendo o pagamento do mesmo NSU e valor
  Quando o job de conciliação executa
  Então o recon_result da transação é MATCHED
  E a entrada correspondente na receivables_schedule é baixada como paga

Cenário: Divergência de valor
  Dado uma transação CONFIRMED de "100,00"
  E o arquivo da adquirente registra pagamento de "98,00" para o mesmo NSU
  Quando o job de conciliação executa
  Então é criada uma divergence do tipo AMOUNT_MISMATCH com delta de "2,00" em estado OPEN
  E um evento é publicado em bifrost.recon.divergences

Cenário: Vendido e não pago
  Dado uma transação CONFIRMED há mais de D+N dias sem registro em nenhum arquivo da adquirente
  Quando o job de aging executa
  Então é criada uma divergence do tipo MISSING_EXTERNAL

Cenário: Reprocessamento idempotente de arquivo
  Dado um arquivo CNAB já processado (mesmo checksum)
  Quando o arquivo é submetido novamente
  Então o batch é ignorado com status DUPLICATE e nenhuma projeção é alterada

Cenário: Hot path intocado com o módulo fora do ar
  Dado o módulo de conciliação completamente indisponível
  Quando transações são autorizadas nas Cells
  Então a latência e a disponibilidade do authorize não sofrem alteração
  E os eventos ficam retidos no Kafka para consumo posterior
```

## 13. Plano de Entrega

- **Fatia 1:** consumer Kafka + projeção `settled_view` (com replay/backfill) + métricas de lag.
- **Fatia 2:** ingestão CNAB 240 + `recon_batch`/`recon_record` + idempotência por checksum.
- **Fatia 3:** motor de matching + `divergence` + API de fila de divergências.
- **Fatia 4:** agenda de recebíveis (regras D+N versionadas) + baixa por arquivo.
- **Fatia 5:** CNAB 400 e ISO 20022 (camt.053) + dashboards + export CSV.
- **DoR:** priorização de negócio confirmada (spec é `future`); definição das adquirentes-piloto e layouts de arquivo obtidos; capacidade no PostgreSQL Reporting dimensionada.
- **DoD:** cenários da seção 12 verdes com arquivos reais anonimizados; runbook de divergências; **ADR registrando a decisão módulo vs serviço próprio** revisada com o resultado da operação-piloto.

## 14. Referências

- Fontes legadas transformadas: [`v1/Forseti/docs/ARCHITECTURE-OVERVIEW.md`](../../v1/Forseti/docs/ARCHITECTURE-OVERVIEW.md) (fluxo de reconciliação diária, ciclo do recebível, CNAB 240/400, ISO 20022), [`v1/Forseti/docs/components/forseti-core.md`](../../v1/Forseti/docs/components/forseti-core.md) (precificação/agendamento D+N), [`v1/Forseti/docs/components/forseti-controller.md`](../../v1/Forseti/docs/components/forseti-controller.md) (jobs batch, lock distribuído, checkpointing), [`v1/Forseti/docs/components/forseti-api.md`](../../v1/Forseti/docs/components/forseti-api.md) (consultas de extrato/recebíveis).
- Documentos v2 relacionados: [`v2/services/huginn.md`](../../v2/services/huginn.md) (outbox §3.6 — "não existe estado SETTLED"), [`v2/README.md`](../../v2/README.md) (histórico 5.2.0 — remoção de settlement/Forseti), [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
