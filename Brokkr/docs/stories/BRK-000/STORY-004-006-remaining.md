# BRK-000 / STORY-004 through STORY-006

---

## STORY-004: Metrics Server

**Estimativa:** 13 story points | **Prioridade:** P1

### Objetivo
Implementar `brokkr-metrics-server`, um sidecar que coleta métricas internas do Brokkr (mitosis_duration, cell_creation_errors, cooldown_triggered) e as expõe em `/metrics` para Prometheus.

### Métricas Obrigatórias

```
brokkr_cells_total (counter)
  labels: [namespace, cell_name, phase]

brokkr_cell_creation_errors_total (counter)
  labels: [reason]

brokkr_mitosis_duration_seconds (histogram)
  labels: [source_cell, status]

brokkr_mitosis_triggered_total (counter)
  labels: [reason, cooldown_respected]

brokkr_reconciliation_duration_seconds (histogram)
  labels: [resource_kind, operation]

brokkr_cooldown_period_remaining_seconds (gauge)
  labels: [cell_name]
```

### Testes
- ✅ Métricas expostas em formato Prometheus
- ✅ Scrape endpoint `/metrics` responde com sucesso
- ✅ Alertas funcionam (RULE-001 violations detectadas)

---

## STORY-005: Sindri Integration

**Estimativa:** 21 story points | **Prioridade:** P1

### Objetivo
Integrar Brokkr com **Sindri** (operador global) para:
1. Pull de Cell templates versionadas
2. Push de status/heartbeat
3. Verificação de assinatura de imagens Sigstore
4. Notificação de eventos significativos

### Interfaces

```go
// Sindri API Client
type SindriClient interface {
  GetCellTemplate(ctx, version string) (*CellTemplate, error)
  PushCellHeartbeat(ctx, cell *Cell) error
  VerifyImageSignature(ctx, image string) (bool, error)
  ReportMitosisEvent(ctx, event *MitosisEvent) error
}

// Heartbeat every 60s
func (b *Brokkr) sendHeartbeat(ctx context.Context) {
  cells := b.listActiveCells(ctx)
  for _, cell := range cells {
    b.sindriClient.PushCellHeartbeat(ctx, cell)
  }
}
```

### Testes
- ✅ Heartbeat enviado a cada 60s
- ✅ Image signature verificada antes de deploy
- ✅ Fallback se Sindri indisponível (24h autonomy)

---

## STORY-006: Observabilidade

**Estimativa:** 34 story points | **Prioridade:** P1

### Objetivo
Implementar observabilidade completa do Brokkr:
- **Traces:** Cada reconciliação cria span raiz
- **Metrics:** Dashboards Grafana para TPS, CPU, mitosis rate
- **Logs:** JSON estruturado com trace_id/span_id
- **SLIs/SLOs:** Defini métricas de saúde operacional

### SLIs (Service Level Indicators)

| SLI | Métrica | Target |
|-----|---------|--------|
| **Reconciliation Latency** | P99 tempo reconciliação | < 30s |
| **Cell Availability** | % cells ready | 99.9% |
| **Mitosis Success Rate** | mitosis_success / mitosis_total | 95% |
| **Error Budget (30-day)** | Falhas permitidas | 1 falha |

### SLOs (Service Level Objectives)

```
IF mitosis_success_ratio < 0.95 over 30 days THEN ALERT
IF reconciliation_p99 > 30s over 5min THEN ALERT
IF cell_ready_ratio < 0.999 over 5min THEN ALERT
```

### Dashboards Grafana

1. **Brokkr Health** — Reconciliation rate, error rate, latency
2. **Cell Lifecycle** — Provisioning timeline, Mitosis history
3. **Resource Usage** — CPU, memory, network per Cell
4. **Alerts** — SLO violations, SLI trends

### Testes
- ✅ Traces correlam eventos reconciliação
- ✅ Dashboards carregam sem erro
- ✅ Alertas disparam corretamente

---

## Summary Table

| Story | Title | Points | Status | Blocker |
|-------|-------|--------|--------|---------|
| **001** | Operator CRDs | 21 | Draft | — |
| **002** | The Forge | 34 | Draft | 001 |
| **003** | Cell Splitting | 55 | Draft | 001, 002 |
| **004** | Metrics Server | 13 | Draft | 001 |
| **005** | Sindri Integration | 21 | Draft | 001, 002 |
| **006** | Observability | 34 | Draft | 001, 004 |
| **TOTAL** | BRK-000 Epic | **178** | — | — |

