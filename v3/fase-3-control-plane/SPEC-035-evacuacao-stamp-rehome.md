---
id: SPEC-035
title: "Evacuação de Stamp (ReHome / Disaster Recovery)"
phase: 3
services: [sindri, heimdall, vanir, muninn]
depends_on: [SPEC-033]
status: ready
sources:
  - v1/Bifrost/docs/flows/FLUXO-EVACUACAO-STAMP.md
v2_refs:
  - v2/flows/fluxos-cross-service.md
  - v2/services/sindri.md
  - v2/services/heimdall.md
  - v2/services/muninn.md
---

# SPEC-035 — Evacuação de Stamp (ReHome / Disaster Recovery)

## 1. Objetivo

Especificar o mecanismo de emergência para retirar todo o tráfego de um Stamp que falhou ou precisa de manutenção crítica, usando a estratégia **Soft Rehome**: bandeira de indisponibilidade + redirecionamento dinâmico, sem reescrever o `home_stamp` dos merchants no master data. Cobre o fluxo manual (SRE) e o automático (Sindri Watchdog), o papel de cada serviço, o runbook com RTO, o teste de chaos e a reversão (re-ocupação) com garantia de consistência do master data.

## 2. Valor de Negócio

- **Problema:** a perda de um Stamp regional sem procedimento de evacuação significa indisponibilidade total para todos os merchants cuja Home Cell vive nele. Reescrever o registro mestre de milhares de merchants durante um incidente é lento e arriscado — o v1 já concluiu isso ao escolher o Soft Rehome.
- **Beneficiários:** merchants (transações continuam via Spare), SREs (procedimento ensaiado, um comando), negócio (RTO minutos em vez de horas), compliance (DR demonstrável).
- **Métrica de sucesso:** RTO de evacuação ≤ 10 min (comando → >99% do tráfego nos Spares); zero corrupção de master data; failback sem janela adicional de indisponibilidade.

## 3. Escopo

- **Fluxo manual:** comando `bifrost-cli stamp evacuate <id> --reason <r>` (via API do Sindri), com two-person rule.
- **Fluxo automático:** Sindri Watchdog consumindo métricas do Thanos Global (heartbeat do Brokkr, taxa de erro, latência), máquina de estados HEALTHY → SUSPECT → EVACUATING e guardrails anti-cascata.
- **Papel de cada serviço:** Sindri comanda e propaga; Heimdall retira o Stamp dos mapas e promove Spare Cells; Vanir marca o Stamp `UNAVAILABLE` na tabela de saúde e redireciona placements; Muninn detecta o novo mapa (ou falha de conexão) e migra para a Spare Cell com header `x-failover-origin`.
- **Bandeira de indisponibilidade:** tabela `stamp_health` no PostgreSQL Global — decorator de leitura no Placement, sem UPDATE em `merchants.home_stamp`.
- **Runbook** numerado com comandos, verificações e RTO por etapa (§6.5); **teste de chaos** (partição/queda do Stamp) alinhado ao §11.3 do [SAD](../../v2/flows/fluxos-cross-service.md).
- **Reversão (re-ocupação):** `bifrost-cli stamp restore <id>`, failback suave do Muninn e reconciliação de consistência do master data.

## 4. Fora de Escopo

- **Hard Rehome** (migração definitiva de merchants com movimentação de dados entre Cells) — spec futura de re-homing permanente; aqui os dados quentes permanecem no Stamp original e as transações no Spare são novas (o modelo de dados do gateway é append-only por Cell).
- Provisionamento de Stamp substituto — reuso da [SPEC-033](SPEC-033-sindri-brokkr-crds-provisionamento.md) (`POST /stamps/provision`).
- SiP (Stand-in Processing) intra-Cell e buffer local do Huginn — fluxo próprio do gateway (fase 4); evacuação atua no nível do Stamp inteiro.
- Failover client-side de rotina (Home → Spare por timeout pontual) — já especificado no [Muninn v2](../../v2/services/muninn.md); esta spec trata da retirada **coordenada** do Stamp.

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-033 | Estados `Draining` do CRD Stamp, API do Sindri e eventos `bifrost.infra.stamps`. |
| Serviço/Infra v2 | Thanos/Prometheus Global | Sinais de saúde para o Watchdog. |
| Serviço/Infra v2 | [Heimdall](../../v2/services/heimdall.md) | Regeneração e assinatura de mapas de topologia (Svalinn ES256). |
| Serviço/Infra v2 | [Vanir](../../v2/services/vanir.md) | Tabela de saúde + decorator de Placement. |
| Serviço/Infra v2 | Kafka Global | Propagação dos eventos de evacuação (`bifrost.infra.stamps`). |

## 6. Arquitetura e Design

**Estratégia Soft Rehome (herdada do v1):** a identidade lógica (`merchants.home_stamp`) não muda durante o incidente. A indisponibilidade é um **estado sobreposto** (`stamp_health`), consultado em todos os caminhos de leitura de topologia. Vantagens: reversão instantânea, zero risco de escrita em massa no master data, e o mapa entregue ao SDK já vem corrigido (o cliente não precisa saber da falha).

### 6.1 Fluxo manual (SRE)

```mermaid
sequenceDiagram
    autonumber
    actor SRE as SRE
    participant SIN as Sindri
    participant K as Kafka Global
    participant HEI as Heimdall
    participant VAN as Vanir
    participant MUN as Muninn SDK
    participant PG as PostgreSQL Global

    SRE->>SIN: POST /api/v1/stamps/{id}/evacuate {reason} (two-person rule)
    SIN->>SIN: CR Stamp: phase → Draining
    SIN->>PG: UPDATE stamp_registry SET phase='DRAINING'
    SIN->>K: publish StampEvacuated {stamp_id, reason} (bifrost.infra.stamps)

    par Discovery (corte rápido na borda)
        K->>HEI: StampEvacuated
        HEI->>PG: Lê Cells afetadas e Spares
        HEI->>HEI: Regenera mapas (promove Spare Cell a primária)
        HEI->>HEI: Solicita assinatura ES256 ao Svalinn e atualiza cache/CDN
    and Master Data (consistência)
        K->>VAN: StampEvacuated
        VAN->>PG: UPSERT stamp_health {stamp_id, status: UNAVAILABLE}
    end

    MUN->>HEI: Poll periódico OU erro de conexão na Home Cell
    HEI-->>MUN: Novo mapa assinado (Spare como primária)
    MUN->>MUN: Valida assinatura + troca de destino
    MUN->>MUN: Transaciona no Spare com header x-failover-origin: {stamp_id}

    Note over VAN: Novos placements/consultas
    VAN->>VAN: GetPlacement(MerchantX): home=stamp evacuado?
    VAN->>VAN: stamp_health=UNAVAILABLE → seleciona Spare deterministicamente
    VAN-->>MUN: Retorna Spare como se fosse o Home
```

### 6.2 Fluxo automático (Sindri Watchdog)

Sinais (Thanos Global, poll a cada 30s, herdados do v1): falha de heartbeat do Brokkr > 3 min; `rate(5xx) > 5%` por 5 min; `p99 > 1s` por 10 min.

```mermaid
stateDiagram-v2
    [*] --> HEALTHY
    HEALTHY --> SUSPECT: Alerta disparado (qualquer sinal)
    SUSPECT --> HEALTHY: Alerta resolvido dentro do grace period
    SUSPECT --> EVACUATING: Grace period excedido (10 min)
    EVACUATING --> DRAINING: Guardrails OK → TriggerEvacuation()
    EVACUATING --> BLOCKED: Guardrail violado → EvacuationBlocked + humano
    BLOCKED --> HEALTHY: Reset manual pós-intervenção (bifrost-cli stamp watchdog-reset)
    DRAINING --> RESTORED: POST /stamps/{id}/restore (manual, pós-correção)
    RESTORED --> HEALTHY: Sinais verdes por 15 min (observação pós-failback)
```

| De | Para | Gatilho | Ação |
| :-- | :-- | :-- | :-- |
| HEALTHY | SUSPECT | Qualquer sinal violado | Alerta `StampSuspect` (P2); inicia grace period 10 min |
| SUSPECT | HEALTHY | Sinais normalizados antes do grace period | Cancela; registra falso-positivo em métrica |
| SUSPECT | EVACUATING | Grace period expirado com sinais ainda violados | Avalia guardrails |
| EVACUATING | DRAINING | Guardrails OK | `TriggerEvacuation()` — mesmo caminho do fluxo manual, `mode=AUTO`; grava `signals` no `evacuation_log` |
| EVACUATING | BLOCKED | Guardrail violado | Evento `EvacuationBlocked` + PagerDuty (P1); automação pausada |
| BLOCKED | HEALTHY | `bifrost-cli stamp watchdog-reset <id>` (humano) | Auditado em `evacuation_log` (action `RESET`) |
| DRAINING | RESTORED | Restore aceito (§6.4) | Publica `StampRestored` |
| RESTORED | HEALTHY | 15 min de sinais verdes pós-failback | Encerra incidente no painel de DR |

**Guardrails anti-cascata (circuit breakers do Watchdog):**

| Guardrail | Regra |
| :-- | :-- |
| Max Evacuation Rate | No máximo 1 Stamp evacuado automaticamente por 60 min. |
| Min Global Capacity | Nunca evacuar automaticamente se capacidade global restante < 50%. |
| Blackout | > 3 Stamps em alerta simultâneo ⇒ pausar automação e acionar humano (PagerDuty) — provável falha sistêmica (ex.: provedor de métricas). |

### 6.3 Papel de cada serviço

| Serviço | Responsabilidade |
| :-- | :-- |
| **Sindri** | Fonte da verdade do estado desejado. Valida two-person rule (manual) ou guardrails (auto), transiciona o CR para `Draining`, publica `StampEvacuated`, aplica taint nos nodes (se o cluster ainda responde) para impedir novos pods. |
| **Heimdall** | Corta o tráfego na borda: ao gerar mapas, se o `home_stamp` do merchant está evacuado, **não** o publica como primário — promove a Spare Cell. Mapas re-assinados (ES256/Svalinn) e cache Dragonfly invalidado. |
| **Vanir** | Consistência: mantém `stamp_health`; o resolver de Placement cruza `home_stamp` com a saúde e devolve o fallback determinístico. Não altera `merchants.home_stamp`. |
| **Muninn** | Reação no edge: detecta novo mapa (poll/TTL) ou falha de conexão, valida assinatura, migra para a Spare com `x-failover-origin`; no failback, espera transações pendentes e retorna suavemente. |

### 6.4 Reversão (re-ocupação) e consistência

1. **Restore:** SRE corrige o Stamp e executa `POST /api/v1/stamps/{id}/restore`. Sindri valida saúde real (probes + métricas por ≥ 15 min verdes) antes de aceitar (`412` caso contrário).
2. **Propagação:** Sindri publica `StampRestored`; Heimdall reinclui o Stamp como primário nos mapas; Vanir marca `stamp_health = HEALTHY`.
3. **Failback suave:** Muninn detecta a Home original no mapa e faz a troca após concluir transações pendentes no Spare (sem corte abrupto).
4. **Reconciliação de master data:** job do Vanir compara `stamp_health` × eventos emitidos × mapas publicados (versões do Heimdall) e alerta divergências; transações executadas nos Spares carregam `x-failover-origin`, permitindo ao Reporting DB atribuí-las ao merchant sem ambiguidade. Nenhum UPDATE retroativo em `merchants` é necessário — é a prova de consistência do Soft Rehome.

### 6.5 Runbook de evacuação (numerado, RTO alvo ≤ 10 min)

Runbook oficial do plantão; versionado junto ao serviço e exercitado em game day trimestral. Tempos por etapa somam o RTO alvo; o cronômetro do RTO inicia no passo 3.

| # | Ação / Comando | Verificação (critério de saída) | Tempo alvo | RTO acumulado |
| :-- | :-- | :-- | :-- | :-- |
| 1 | **Confirmar sinais** no dashboard Bifrost Global (painel DR): `sindri_watchdog_state{stamp_id="X"}`, taxa de 5xx, heartbeat Brokkr | ≥ 2 sinais violados OU decisão de manutenção emergencial registrada no incidente | 2 min | — (pré-comando) |
| 2 | **Abrir incidente** (severidade P1) e convocar segundo aprovador | Incidente com ID; 2 operadores on-line | 1 min | — (pré-comando) |
| 3 | **Disparar evacuação:** `bifrost-cli stamp evacuate stamp-br-south-1 --reason "DC outage" --approver op-ana --approver op-bruno` (chama `POST /api/v1/stamps/{id}/evacuate`) | CLI retorna `202` com `evacuation_id`; `409/403` ⇒ seguir mensagem (guardrail/estado/aprovador repetido) | 1 min | 1 min |
| 4 | **Verificar propagação do evento:** `bifrost-cli stamp status stamp-br-south-1` | CR `Stamp.phase = Draining`; `StampEvacuated` visível no tópico (`kafka-console-consumer` ou painel); `stamp_registry.phase='DRAINING'` | 1 min | 2 min |
| 5 | **Verificar corte na borda (Heimdall):** painel `heimdall_map_regen_duration_ms` + `bifrost-cli topology map <merchant-amostra>` | Mapas de amostra retornam Spare como primária, assinatura ES256 válida, `map_version` incrementada — em < 60s do passo 3 | 1 min | 3 min |
| 6 | **Verificar master data (Vanir):** `SELECT status FROM stamp_health WHERE stamp_id='stamp-br-south-1'` (read-only) ou `bifrost-cli stamp health` | `status = UNAVAILABLE`; `vanir_placement_fallback_total{stamp_id}` crescendo | 1 min | 4 min |
| 7 | **Acompanhar migração do tráfego:** painel DR — TPS por Stamp e `muninn_failover_active_devices` | > 99% do TPS original do Stamp evacuado presente nos Spares; tráfego residual < 1% | 5 min | 9 min |
| 8 | **Registrar RTO e congelar evidências:** conferir `sindri_evacuation_rto_seconds` e `evacuation_log` (approvals, signals, rto_seconds) | Registro completo no `evacuation_log`; RTO ≤ 10 min anotado no incidente | 1 min | 10 min |
| 9 | **Estabilização:** manter Stamp em `Draining`; planejar correção. NÃO destruir o Stamp (dados quentes permanecem nas Cells originais) | Plano de correção com owner; alerta de tráfego residual (> 1% após 15 min) silencioso | — | pós-RTO |
| 10 | **Failback (quando corrigido):** validar 15 min de sinais verdes → `bifrost-cli stamp restore stamp-br-south-1 --approver op-ana --approver op-caio` → verificar `StampRestored`, mapas com Home original, `stamp_health=HEALTHY`, retorno suave do SDK e job de reconciliação sem divergências | Restore `202`; `412` se saúde insuficiente; painel DR sem devices em failover após TTL dos mapas | 15 min obs. + 5 min exec. | — (fora do RTO de evacuação) |

**Abort:** se qualquer verificação dos passos 4–6 falhar por > 5 min, escalar para o líder de incidente; o estado `Draining` é seguro de manter (não destrói nada) — nunca reverter à força sem diagnóstico.

## 7. Contratos

### 7.1 REST (Sindri, OpenAPI 3.0)

Erros em Problem Details (RFC 7807). Autorização: OIDC de operador via CLI + two-person rule; disparo automático somente pela identidade de workload do Watchdog.

#### POST `/api/v1/stamps/{id}/evacuate`

Códigos: `202` iniciada · `403 APPROVALS_REQUIRED` (aprovadores ausentes/repetidos) · `404` · `409 INVALID_PHASE` (não está Ready/Capped) / `GUARDRAIL_VIOLATION` (modo auto) · `422` reason ausente.

```json
// Request
{ "reason": "DC outage — power failure", "approvals": ["op-ana", "op-bruno"] }
```

```json
// Response 202
{ "evacuation_id": "ev-20260820-0001", "stamp_id": "stamp-br-south-1", "phase": "Draining", "mode": "MANUAL", "started_at": "2026-08-20T16:00:05Z", "affected_cells": 17, "affected_merchants": 4210 }
```

```json
// Response 409 (Problem Details)
{ "type": "https://bifrost.io/problems/guardrail-violation", "title": "Evacuação bloqueada por guardrail", "status": 409, "code": "GUARDRAIL_VIOLATION", "detail": "Min Global Capacity: capacidade restante 43% < 50%.", "guardrail": "MIN_GLOBAL_CAPACITY", "trace_id": "00-eeff0011aabb-cc22-01" }
```

#### POST `/api/v1/stamps/{id}/restore`

Códigos: `202` aceito · `404` · `409 NOT_DRAINING` · `412 HEALTH_CHECK_FAILED` (sinais verdes < 15 min) · `403` two-person rule.

```json
// Request
{ "approvals": ["op-ana", "op-caio"] }
// Response 202
{ "stamp_id": "stamp-br-south-1", "phase": "Ready", "restored_at": "2026-08-21T09:00:00Z", "verified_green_minutes": 22 }
```

#### GET `/api/v1/stamps/{id}/health`

Códigos: `200` · `404`.

```json
// Response 200
{
  "stamp_id": "stamp-br-south-1",
  "watchdog_state": "SUSPECT",
  "signals": [
    { "name": "brokkr_heartbeat", "status": "VIOLATED", "detail": "last heartbeat 4m12s ago (limit 3m)" },
    { "name": "error_rate_5xx", "status": "VIOLATED", "detail": "8.2% over 5m (limit 5%)" },
    { "name": "latency_p99", "status": "OK", "detail": "410ms (limit 1s)" }
  ],
  "grace_period_expires_at": "2026-08-20T16:08:00Z",
  "guardrails": { "max_evacuation_rate": "OK", "min_global_capacity": "OK (68%)", "blackout": "OK (1 stamp em alerta)" }
}
```

### 7.2 Eventos Kafka (AsyncAPI)

Tópico **`bifrost.infra.stamps`**, chave de partição **`stamp_id`** (ordem por Stamp: Evacuated → Restored). **Semântica: at-least-once** (publish + `kafka_fallback` do Sindri); consumidores (Heimdall/Vanir) deduplicam por `event_id` — o UPSERT de `stamp_health` e a regeneração de mapas são idempotentes por natureza.

```json
// bifrost.infra.stamps — StampEvacuated (chave: "stamp-br-south-1")
{
  "event_id": "d4e5f6a7-b8c9-4012-93de-f45601234abc",
  "event_type": "StampEvacuated",
  "timestamp": "2026-08-20T16:00:05Z",
  "trace_id": "00-eeff0011aabb-cc22-01",
  "data": { "stamp_id": "stamp-br-south-1", "reason": "DC outage — power failure", "mode": "MANUAL", "triggered_by": ["op-ana", "op-bruno"], "evacuation_id": "ev-20260820-0001" }
}
```

```json
// bifrost.infra.stamps — StampRestored (chave: "stamp-br-south-1")
{
  "event_id": "e5f6a7b8-c9d0-4123-a4ef-56789abcdef0",
  "event_type": "StampRestored",
  "timestamp": "2026-08-21T09:00:00Z",
  "trace_id": "00-1122ccdd3344-ee55-01",
  "data": { "stamp_id": "stamp-br-south-1", "verified_by": ["op-ana", "op-caio"], "verified_green_minutes": 22, "evacuation_id": "ev-20260820-0001" }
}
```

```json
// bifrost.infra.stamps — EvacuationBlocked (chave: "stamp-br-south-1") — auditoria do Watchdog
{
  "event_id": "f6a7b8c9-d0e1-4234-b5f0-6789abcdef01",
  "event_type": "EvacuationBlocked",
  "timestamp": "2026-08-20T16:10:00Z",
  "trace_id": "00-3344eeff5566-aa77-01",
  "data": { "stamp_id": "stamp-br-south-1", "guardrail": "BLACKOUT", "detail": "4 stamps em alerta simultâneo", "signals_snapshot": { "error_rate_5xx": 8.2, "stamps_in_alert": 4 } }
}
```

Consumidores: Heimdall, Vanir, Portal ([SPEC-034](SPEC-034-bff-portal-operacional.md)), Reporting. Header HTTP `x-failover-origin: {stamp_id}` nas transações redirecionadas (contrato já existente no [Muninn v2](../../v2/services/muninn.md)).

### 7.3 ISO 8583

N/A no fluxo de evacuação em si; as transações redirecionadas seguem os fluxos normais do gateway.

## 8. Modelo de Dados

PostgreSQL Global (Stamp-MGMT), migrations Flyway `V035x__`:

```sql
CREATE TABLE stamp_health (
    stamp_id     VARCHAR(36) PRIMARY KEY REFERENCES stamp_registry(stamp_id),
    status       VARCHAR(14) NOT NULL DEFAULT 'HEALTHY',  -- HEALTHY | SUSPECT | UNAVAILABLE
    reason       VARCHAR(120),
    mode         VARCHAR(8),                              -- MANUAL | AUTO
    changed_by   VARCHAR(64),
    changed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT ck_stamp_health CHECK (status IN ('HEALTHY','SUSPECT','UNAVAILABLE'))
);

CREATE TABLE evacuation_log (                             -- trilha append-only de DR
    id BIGSERIAL PRIMARY KEY,
    evacuation_id VARCHAR(24) NOT NULL,                   -- ev-YYYYMMDD-NNNN (agrupa EVACUATE..RESTORE)
    stamp_id     VARCHAR(36) NOT NULL,
    action       VARCHAR(16) NOT NULL,                    -- EVACUATE | RESTORE | BLOCKED | RESET
    reason       VARCHAR(120),
    approvals    JSONB,                                   -- two-person rule (manual)
    signals      JSONB,                                   -- métricas no disparo (auto)
    rto_seconds  INTEGER,                                 -- medido: comando → 99% tráfego migrado
    trace_id     VARCHAR(64),
    created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT ck_evac_action CHECK (action IN ('EVACUATE','RESTORE','BLOCKED','RESET'))
);
CREATE INDEX idx_evacuation_log_stamp ON evacuation_log (stamp_id, created_at DESC);
CREATE INDEX idx_evacuation_log_evac ON evacuation_log (evacuation_id);
```

**Invariante:** nenhuma migration desta spec toca `merchants.home_stamp` (verificada por teste de arquitetura: nenhum UPDATE em `merchants` nos módulos de evacuação). Retenção do `evacuation_log`: 5 anos (evidência de DR para auditoria).

## 9. Requisitos Não-Funcionais

Herdar [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md). Deltas:

| SLI | SLO |
| :-- | :-- |
| **RTO** (comando → >99% do tráfego nos Spares) | ≤ 10 min (alvo interno: mapas republicados < 60s; resto é TTL/poll do SDK, ≤ 5 min) |
| Detecção automática (falha real → EVACUATING) | ≤ 15 min (grace period de 10 min incluso) |
| Propagação `stamp_health` no Placement | < 5s após o evento |
| **RPO de master data** | 0 (nada é reescrito; estado sobreposto apenas) |
| Failback | Sem janela adicional de indisponibilidade percebida pelo SDK |
| Latência extra por transação redirecionada (Spare vs Home) | < 50ms P95 (mesmo continente) |
| Falso-positivo do Watchdog (evacuação auto indevida) | 0 por trimestre (guardrails + grace period) |

## 10. Segurança

- **Two-person rule** para evacuação manual e restore (aprovadores distintos registrados em `evacuation_log`; API rejeita `approvals` com operador repetido); via CLI com OIDC — o Portal apenas exibe ([SPEC-034](SPEC-034-bff-portal-operacional.md)).
- **Autorização do disparo automático:** somente o Watchdog do Sindri (identidade de workload mTLS) pode publicar `StampEvacuated` com `mode=AUTO`; Heimdall/Vanir rejeitam eventos de origem não autorizada (validação de principal do produtor).
- **Integridade dos mapas:** mapas regenerados são novamente assinados pelo Svalinn (ES256, `kid`) — o SDK rejeita mapas sem assinatura válida, impedindo que um atacante "evacue" merchants para uma célula falsa (ameaça mapeada na SPEC-004).
- **Anti-DoS operacional:** guardrails do §6.2 impedem que métricas envenenadas causem evacuação em massa.

## 11. Observabilidade

- **Métricas:** `sindri_watchdog_state{stamp_id}`, `sindri_evacuations_total{mode,result}`, `sindri_evacuation_rto_seconds` (histograma), `sindri_evacuation_blocked_total{guardrail}`, `heimdall_map_regen_duration_ms`, `vanir_placement_fallback_total{stamp_id}`, `muninn_failover_active_devices` (via telemetria agregada do SDK).
- **Alertas:** `StampSuspect` (P2), `StampEvacuated` (P1, sempre pagea), `EvacuationBlocked` (P1 — automação pausada, requer humano), tráfego residual no Stamp evacuado > 1% após 15 min (P1), divergência mapa×stamp_health (P2).
- **Dashboard:** painel de DR no **Bifrost Global** ([`dashboards.md`](../../v2/operations/dashboards.md)): estado do Watchdog por Stamp, evacuações ativas, RTO medido, devices em failover.
- **Runbook:** procedimento completo no §6.5; exercitado em game day trimestral com registro do RTO medido.

## 12. Critérios de Aceite

```gherkin
Cenário: Evacuação manual dentro do RTO
  Dado um Stamp "br-south-1" saudável servindo 100 merchants
  Quando o SRE executa a evacuação com dois aprovadores distintos
  Então o evento StampEvacuated é publicado em bifrost.infra.stamps e o CR transita para Draining
  E o Heimdall republica mapas assinados com as Spare Cells como primárias em menos de 60s
  E o Vanir passa a responder o Spare para consultas de placement dos merchants afetados
  E mais de 99% do tráfego chega aos Spares em menos de 10 minutos

Cenário: Two-person rule rejeita aprovador repetido
  Dado uma chamada de evacuação com approvals ["op-ana", "op-ana"]
  Quando o Sindri valida a requisição
  Então a resposta é 403 APPROVALS_REQUIRED
  E nenhuma evacuação é iniciada

Cenário: Master data preservado durante a evacuação (Soft Rehome)
  Dado merchants com home_stamp "br-south-1" e o Stamp evacuado
  Quando qualquer leitura de topologia ou placement é feita
  Então a coluna merchants.home_stamp permanece "br-south-1" no banco
  E as respostas retornam o Spare por efeito da tabela stamp_health

Cenário: Evacuação automática com guardrails satisfeitos
  Dado o Watchdog observando taxa de erro de 15% no Stamp por mais de 5 minutos
  E capacidade global restante acima de 50% e nenhuma evacuação na última hora
  Quando o grace period de 10 minutos expira sem recuperação
  Então o Sindri dispara a evacuação com mode=AUTO
  E o registro em evacuation_log contém os sinais métricos do disparo

Cenário: Guardrail bloqueia evacuação em cascata
  Dado 4 Stamps entrando em alerta simultaneamente
  Quando o Watchdog avalia o disparo automático
  Então nenhuma evacuação é executada
  E o evento EvacuationBlocked {guardrail: BLACKOUT} é publicado
  E o plantão é acionado via PagerDuty
  E após intervenção humana o estado BLOCKED só sai via watchdog-reset auditado

Cenário: Failover do dispositivo com rastreabilidade
  Dado um terminal cuja Home Cell vive no Stamp evacuado
  Quando o SDK obtém o novo mapa assinado (ou falha ao conectar na Home)
  Então valida a assinatura ES256 e passa a transacionar na Spare Cell
  E toda transação redirecionada carrega o header x-failover-origin com o Stamp de origem

Cenário: Evento de evacuação duplicado é inócuo
  Dado que o Heimdall e o Vanir já processaram o StampEvacuated "ev-20260820-0001"
  Quando o mesmo evento (mesmo event_id) é reentregue pelo Kafka
  Então o UPSERT de stamp_health e a regeneração de mapas não produzem mudança de estado
  E nenhuma nova versão de mapa é publicada

Cenário: Reversão (re-ocupação) com failback suave
  Dado um Stamp evacuado já corrigido e com sinais verdes por 15 minutos
  Quando o SRE executa o restore com dois aprovadores
  Então StampRestored é publicado, os mapas voltam a apontar a Home original
  E o SDK retorna à Home após concluir as transações pendentes no Spare
  E o job de reconciliação do Vanir não encontra divergências de master data

Cenário: Restore prematuro é recusado
  Dado um Stamp em Draining com sinais verdes há apenas 5 minutos
  Quando o SRE tenta o restore
  Então a resposta é 412 HEALTH_CHECK_FAILED
  E o Stamp permanece em Draining

Cenário: Teste de chaos — partição do Stamp
  Dado o cenário de chaos "particionar Stamp do Stamp-MGMT" executado em staging
  Quando o Stamp fica inalcançável por mais que o grace period
  Então a evacuação automática ocorre respeitando os guardrails
  E nenhuma transação é perdida (idempotency_key previne duplicatas no retorno)
  E o relatório do game day registra o RTO medido em sindri_evacuation_rto_seconds
```

## 13. Plano de Entrega

| Fatia | Tamanho | Conteúdo | DoR | DoD |
| :-- | :-- | :-- | :-- | :-- |
| **S1 — Bandeira e Placement** | M | Tabela `stamp_health`, decorator no resolver de Placement do Vanir, consumo de `StampEvacuated` | SPEC-033 S4 (CRD Stamp + `bifrost.infra.stamps`); SPEC-031 S4 (Placement) | Placement retorna Spare com `stamp_health=UNAVAILABLE` em < 5s do evento; invariante de `merchants.home_stamp` coberta por teste |
| **S2 — Corte na borda** | M | Promoção de Spare no gerador de mapas do Heimdall + re-assinatura ES256 + invalidação de cache Dragonfly | S1 concluída; assinatura de mapas do Heimdall operacional | Mapa de amostra regenerado e assinado < 60s após evento (medido); SDK de teste valida e troca de destino |
| **S3 — Comando manual** | M | Endpoints evacuate/restore no Sindri, two-person rule, `evacuation_log`, integração `bifrost-cli` | S1/S2 em staging; CLI com OIDC | 202/403/409/412 testados; runbook §6.5 executável ponta a ponta em staging (dry-run) |
| **S4 — Watchdog** | G | Sinais do Thanos, máquina de estados §6.2, guardrails, disparo automático auditado, `EvacuationBlocked`, `watchdog-reset` | S3 concluída; Thanos agregando métricas de ≥ 2 Stamps em staging | Cenários auto/guardrail/blocked automatizados com métricas sintéticas; snapshot de sinais gravado no log |
| **S5 — Failback + chaos** | G | Restore com verificação de saúde (15 min verdes), reconciliação do Vanir, game day de chaos com medição de RTO e runbook validado | S1–S4 completas; staging com ≥ 2 Stamps e Spare Cells | Game day executado com RTO ≤ 10 min documentado; failback sem janela percebida; relatório de DR arquivado |

- **DoR global:** SPEC-033 entregue (CRD Stamp com estado Draining, eventos `bifrost.infra.stamps`); ambiente de staging com ≥ 2 Stamps e Spare Cells configuradas; Thanos agregando métricas dos Stamps.
- **DoD global:** cenários Gherkin automatizados onde couber + game day executado com RTO ≤ 10 min documentado; runbook revisado pelo plantão; alertas e painel de DR publicados; invariante de master data verificada por teste.

## 14. Referências

- **Fontes v1:** `v1/Bifrost/docs/flows/FLUXO-EVACUACAO-STAMP.md` (estratégia Soft Rehome, fluxos manual/automático, guardrails, failback — adaptado à stack v2: PostgreSQL Global como registro, publicação de mapas via API REST assinada do Heimdall com cache Dragonfly, eventos via Kafka Global).
- **Documentos v2:** [`v2/flows/fluxos-cross-service.md`](../../v2/flows/fluxos-cross-service.md) (§11.3 — cenários de chaos) · [`v2/services/sindri.md`](../../v2/services/sindri.md) · [`v2/services/heimdall.md`](../../v2/services/heimdall.md) · [`v2/services/vanir.md`](../../v2/services/vanir.md) · [`v2/services/muninn.md`](../../v2/services/muninn.md) · [`v2/operations/dashboards.md`](../../v2/operations/dashboards.md) · [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
