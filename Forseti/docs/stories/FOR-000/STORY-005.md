# FOR-000 / STORY-005: API REST

**Epic:** FOR-000 — Fundação Forseti | **Status:** Draft | **Estimativa:** 1.5 semanas | **Bloqueado por:** STORY-001 through STORY-004

## 1. Objetivo

Implementar **REST API** para acesso a dados de settlement, triggeraction de liquidação, e export de arquivos CNAB.

---

## 2. Endpoints

### Settlement Queries

```
GET /api/v1/merchants/{mid}/settlement/schedule
  → Agenda de recebíveis do merchant (próximos 30 dias)

GET /api/v1/merchants/{mid}/settlement/payables
  → Lista de payables por data de pagamento

GET /api/v1/merchants/{mid}/settlement/summary
  → Resumo: total a receber, data próximo pagamento, status

GET /api/v1/settlement/reconciliation?brand=VISA&date=2026-02-17
  → Relatório de reconciliação (admin only)
```

### Payout/Export

```
POST /api/v1/payout/generate
  Request: { settlement_date: "2026-02-17", format: "CNAB" }
  Response: { file_id, url, status }

GET /api/v1/payout/files/{file_id}
  → Download CNAB 240 file (signed URL)
```

### Anticipation

```
POST /api/v1/merchants/{mid}/anticipation/request
  Request: { amount_cents: 50000, requested_date: "2026-02-20" }
  Response: { anticipation_id, discount_cents, net_amount, status }

GET /api/v1/merchants/{mid}/anticipation/{anticipation_id}
  → Status da solicitação
```

---

## 3. Response Contracts

```protobuf
message PayableResponse {
  string payable_id = 1;
  int64 amount_cents = 2;
  string settlement_date = 3;
  string status = 4;
  int32 transaction_count = 5;
}

message ReconciliationReportResponse {
  string report_id = 1;
  string card_brand = 2;
  int64 bifrost_total = 3;
  int64 brand_total = 4;
  int64 difference = 5;
  string status = 6;                // "MATCHED", "DIVERGENT"
  repeated DivergenceResponse divergences = 7;
}
```

---

## 4. Critérios de Aceitação (Gherkin)

```gherkin
Feature: Forseti REST API

Scenario: Get settlement schedule
  Given merchant MID-123
  When GET /api/v1/merchants/MID-123/settlement/schedule
  Then response contains:
    - Next payable date
    - Amount (in centavos)
    - Settlement tier (D+1, D+30)

Scenario: Generate CNAB file
  Given settlement complete for 2026-02-17
  When POST /api/v1/payout/generate { format: "CNAB" }
  Then CNAB 240 file is generated
    And signed URL is returned
    And file status is "READY"

Scenario: Reconciliation report (admin)
  Given admin role
  When GET /api/v1/settlement/reconciliation?brand=VISA
  Then report shows:
    - Totals: Bifrost vs Visa
    - Divergences (if any)
    - Investigation status
```

---

## 5. Sub-tarefas

- [ ] 5.1: REST endpoints for settlement queries
- [ ] 5.2: Authentication + authorization (API keys, roles)
- [ ] 5.3: Payout file generation (CNAB 240)
- [ ] 5.4: File download with signed URLs
- [ ] 5.5: Anticipation request flow
- [ ] 5.6: Error handling (RFC 7807)
- [ ] 5.7: Rate limiting
- [ ] 5.8: Testes de integração
- [ ] 5.9: OpenAPI 3.0 documentation
- [ ] 5.10: Sample requests + postman collection

---

## 6. Security

- **Authentication**: API Key (X-API-Key header)
- **Authorization**: Role-based (merchant, admin)
- **Data masking**: PAN não é retornado
- **Rate limiting**: 1000 req/min per API key
