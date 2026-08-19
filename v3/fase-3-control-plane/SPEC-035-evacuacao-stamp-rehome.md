---
id: SPEC-035
title: "Evacuação de Stamp (ReHome / Disaster Recovery)"
phase: 3
services: [sindri, heimdall, vanir, muninn]
depends_on: [SPEC-033]
status: proposed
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
- **Runbook** com passos, RTO alvo e critérios de verificação; **teste de chaos** (partição/queda do Stamp) alinhado ao §11.3 do [SAD](../../v2/flows/fluxos-cross-service.md).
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
| Serviço/Infra v2 | Kafka Global | Propagação dos eventos de evacuação. |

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

Sinais (Thanos Global, herdados do v1): falha de heartbeat do Brokkr > 3 min; `rate(5xx) > 5%` por 5 min; `p99 > 1s` por 10 min.

```mermaid
stateDiagram-v2
    [*] --> HEALTHY
    HEALTHY --> SUSPECT: Alerta disparado
    SUSPECT --> HEALTHY: Alerta resolvido
    SUSPECT --> EVACUATING: Grace period excedido (10 min)
    EVACUATING --> DRAINING: Guardrails OK → TriggerEvacuation()
    EVACUATING --> BLOCKED: Guardrail violado → alarme + humano
    DRAINING --> RESTORED: sindri restore (manual, pós-correção)
    BLOCKED --> [*]
    RESTORED --> [*]
```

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

1. **Restore:** SRE corrige o Stamp e executa `POST /api/v1/stamps/{id}/restore`. Sindri valida saúde real (probes + métricas por ≥ 15 min verdes) antes de aceitar.
2. **Propagação:** Sindri publica `StampRestored`; Heimdall reinclui o Stamp como primário nos mapas; Vanir marca `stamp_health = HEALTHY`.
3. **Failback suave:** Muninn detecta a Home original no mapa e faz a troca após concluir transações pendentes no Spare (sem corte abrupto).
4. **Reconciliação de master data:** job do Vanir compara `stamp_health` × eventos emitidos × mapas publicados (versões do Heimdall) e alerta divergências; transações executadas nos Spares carregam `x-failover-origin`, permitindo ao Reporting DB atribuí-las ao merchant sem ambiguidade. Nenhum UPDATE retroativo em `merchants` é necessário — é a prova de consistência do Soft Rehome.

## 7. Contratos

- **REST (Sindri, OpenAPI 3.0):**

| Endpoint | Método | Descrição |
| :-- | :-- | :-- |
| `/api/v1/stamps/{id}/evacuate` | POST | Body: `{reason, approvals: [op1, op2]}`. Inicia evacuação. `409` se guardrail/estado inválido. |
| `/api/v1/stamps/{id}/restore` | POST | Reverte a evacuação após verificação de saúde. |
| `/api/v1/stamps/{id}/health` | GET | Estado do Watchdog (HEALTHY/SUSPECT/…) + sinais que o sustentam. |

- **Eventos Kafka (AsyncAPI):**

| Tópico | Chave | Evento | Payload (resumo) |
| :-- | :-- | :-- | :-- |
| `bifrost.infra.stamps` | `stamp_id` | `StampEvacuated` | `{stamp_id, reason, mode: MANUAL|AUTO, triggered_by, at}` |
| `bifrost.infra.stamps` | `stamp_id` | `StampRestored` | `{stamp_id, at, verified_by}` |
| `bifrost.infra.stamps` | `stamp_id` | `EvacuationBlocked` | `{stamp_id, guardrail, at}` (auditoria do Watchdog) |

  Consumidores: Heimdall, Vanir, Portal ([SPEC-034](SPEC-034-bff-portal-operacional.md)), Reporting. Header HTTP `x-failover-origin: {stamp_id}` nas transações redirecionadas (contrato já existente no [Muninn v2](../../v2/services/muninn.md)).

- **ISO 8583:** N/A no fluxo de evacuação em si; as transações redirecionadas seguem os fluxos normais do gateway.

## 8. Modelo de Dados

PostgreSQL Global (Stamp-MGMT):

```sql
CREATE TABLE stamp_health (
    stamp_id     VARCHAR(36) PRIMARY KEY REFERENCES stamp_registry(stamp_id),
    status       VARCHAR(14) NOT NULL DEFAULT 'HEALTHY',  -- HEALTHY | SUSPECT | UNAVAILABLE
    reason       VARCHAR(120),
    mode         VARCHAR(8),                              -- MANUAL | AUTO
    changed_by   VARCHAR(64),
    changed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE evacuation_log (                             -- trilha append-only de DR
    id BIGSERIAL PRIMARY KEY,
    stamp_id     VARCHAR(36) NOT NULL,
    action       VARCHAR(16) NOT NULL,                    -- EVACUATE | RESTORE | BLOCKED
    reason       VARCHAR(120),
    approvals    JSONB,                                   -- two-person rule (manual)
    signals      JSONB,                                   -- métricas no disparo (auto)
    rto_seconds  INTEGER,                                 -- medido: comando → 99% tráfego migrado
    trace_id     VARCHAR(64),
    created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

**Invariante:** nenhuma migration desta spec toca `merchants.home_stamp`. Retenção do `evacuation_log`: 5 anos (evidência de DR para auditoria).

## 9. Requisitos Não-Funcionais

Herdar [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md). Deltas:

| SLI | SLO |
| :-- | :-- |
| **RTO** (comando → >99% do tráfego nos Spares) | ≤ 10 min (alvo interno: mapas republicados < 60s; resto é TTL/poll do SDK) |
| Detecção automática (falha real → EVACUATING) | ≤ 15 min (grace period incluso) |
| Propagação `stamp_health` no Placement | < 5s após o evento |
| **RPO de master data** | 0 (nada é reescrito; estado sobreposto apenas) |
| Failback | Sem janela adicional de indisponibilidade percebida pelo SDK |

## 10. Segurança

- **Two-person rule** para evacuação manual e restore (aprovadores distintos registrados em `evacuation_log`); via CLI com OIDC — o Portal apenas exibe ([SPEC-034](SPEC-034-bff-portal-operacional.md)).
- **Autorização do disparo automático:** somente o Watchdog do Sindri (identidade de workload mTLS) pode publicar `StampEvacuated` com `mode=AUTO`; Heimdall/Vanir rejeitam eventos de origem não autorizada (validação de principal).
- **Integridade dos mapas:** mapas regenerados são novamente assinados pelo Svalinn (ES256, `kid`) — o SDK rejeita mapas sem assinatura válida, impedindo que um atacante "evacue" merchants para uma célula falsa (ameaça mapeada na SPEC-004).
- **Anti-DoS operacional:** guardrails do §6.2 impedem que métricas envenenadas causem evacuação em massa.

## 11. Observabilidade

- **Métricas:** `sindri_watchdog_state{stamp_id}`, `sindri_evacuations_total{mode,result}`, `sindri_evacuation_rto_seconds` (histograma), `sindri_evacuation_blocked_total{guardrail}`, `heimdall_map_regen_duration_ms`, `vanir_placement_fallback_total{stamp_id}`, `muninn_failover_active_devices` (via telemetria agregada do SDK).
- **Alertas:** `StampSuspect` (P2), `StampEvacuated` (P1, sempre pagea), `EvacuationBlocked` (P1 — automação pausada, requer humano), tráfego residual no Stamp evacuado > 1% após 15 min (P1), divergência mapa×stamp_health (P2).
- **Dashboard:** painel de DR no **Bifrost Global** ([`dashboards.md`](../../v2/operations/dashboards.md)): estado do Watchdog por Stamp, evacuações ativas, RTO medido, devices em failover.
- **Runbook (resumo, RTO alvo 10 min):** ① confirmar sinais no dashboard (2 min) → ② `bifrost-cli stamp evacuate` com 2 aprovadores (1 min) → ③ verificar republicação dos mapas e `stamp_health=UNAVAILABLE` (2 min) → ④ acompanhar migração do tráfego até > 99% (5 min) → ⑤ abrir incidente e planejar correção/restore. Passos de verificação e comandos completos versionados junto ao serviço.

## 12. Critérios de Aceite

```gherkin
Cenário: Evacuação manual dentro do RTO
  Dado um Stamp "br-south-1" saudável servindo 100 merchants
  Quando o SRE executa a evacuação com dois aprovadores
  Então o evento StampEvacuated é publicado e o CR transita para Draining
  E o Heimdall republica mapas assinados com as Spare Cells como primárias em menos de 60s
  E o Vanir passa a responder o Spare para consultas de placement dos merchants afetados
  E mais de 99% do tráfego chega aos Spares em menos de 10 minutos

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

Cenário: Failover do dispositivo com rastreabilidade
  Dado um terminal cuja Home Cell vive no Stamp evacuado
  Quando o SDK obtém o novo mapa assinado (ou falha ao conectar na Home)
  Então valida a assinatura ES256 e passa a transacionar na Spare Cell
  E toda transação redirecionada carrega o header x-failover-origin com o Stamp de origem

Cenário: Reversão (re-ocupação) com failback suave
  Dado um Stamp evacuado já corrigido e com sinais verdes por 15 minutos
  Quando o SRE executa o restore com dois aprovadores
  Então StampRestored é publicado, os mapas voltam a apontar a Home original
  E o SDK retorna à Home após concluir as transações pendentes no Spare
  E o job de reconciliação do Vanir não encontra divergências de master data

Cenário: Teste de chaos — partição do Stamp
  Dado o cenário de chaos "particionar Stamp do Stamp-MGMT" executado em staging
  Quando o Stamp fica inalcançável por mais que o grace period
  Então a evacuação automática ocorre respeitando os guardrails
  E nenhuma transação é perdida (idempotency_key previne duplicatas no retorno)
  E o relatório do game day registra o RTO medido em sindri_evacuation_rto_seconds
```

## 13. Plano de Entrega

1. **Fatia 1 — Bandeira e Placement:** tabela `stamp_health`, decorator no resolver de Placement do Vanir, evento `StampEvacuated` consumido.
2. **Fatia 2 — Corte na borda:** lógica de promoção de Spare no gerador de mapas do Heimdall + re-assinatura + invalidação de cache.
3. **Fatia 3 — Comando manual:** endpoints evacuate/restore no Sindri, two-person rule, `evacuation_log`, integração CLI.
4. **Fatia 4 — Watchdog:** sinais do Thanos, máquina de estados, guardrails, disparo automático auditado.
5. **Fatia 5 — Failback + chaos:** restore com verificação de saúde, reconciliação do Vanir, game day de chaos com medição de RTO e runbook validado.

- **DoR:** SPEC-033 entregue (CRD Stamp com estado Draining, eventos `bifrost.infra.stamps`); ambiente de staging com ≥ 2 Stamps e Spare Cells configuradas; Thanos agregando métricas dos Stamps.
- **DoD:** cenários Gherkin automatizados onde couber + game day executado com RTO ≤ 10 min documentado; runbook revisado pelo plantão; alertas e painel de DR publicados; invariante de master data verificada por teste.

## 14. Referências

- **Fontes v1:** `v1/Bifrost/docs/flows/FLUXO-EVACUACAO-STAMP.md` (estratégia Soft Rehome, fluxos manual/automático, guardrails, failback — adaptado: YugabyteDB→PostgreSQL Global, publicação de mapas MinIO/CDN→API REST assinada do Heimdall com cache Dragonfly, RabbitMQ→Kafka Global).
- **Documentos v2:** [`v2/flows/fluxos-cross-service.md`](../../v2/flows/fluxos-cross-service.md) (§11.3 — cenários de chaos) · [`v2/services/sindri.md`](../../v2/services/sindri.md) · [`v2/services/heimdall.md`](../../v2/services/heimdall.md) · [`v2/services/vanir.md`](../../v2/services/vanir.md) · [`v2/services/muninn.md`](../../v2/services/muninn.md) · [`v2/operations/dashboards.md`](../../v2/operations/dashboards.md) · [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
