# FOR-000 / STORY-006: Data Retention + LGPD

**Epic:** FOR-000 — Fundação Forseti | **Status:** Draft | **Estimativa:** 1 semana | **Bloqueado por:** STORY-001, STORY-005

## 1. Objetivo

Implementar **política de retenção de dados** compatível com LGPD (Lei Geral de Proteção de Dados Pessoais) e RULE-FOR-04:
1. Reter PII (dados pessoais) por limite configurável (default: 90 dias)
2. Executar "direito ao esquecimento" < 30 dias (anonimizar, não deletar)
3. Manter auditoria FOREVER (sem PII)
4. Suportar data subject requests (DSR)

---

## 2. Especificação

### 2.1 PII Classification

| Dado | Classificação | Retenção | Ação |
|------|--------------|----------|------|
| PAN mascarado | RESTRITO | 90 dias | Anonimizar após |
| Merchant name | PII | 90 dias | Anonimizar após |
| Email | PII | 90 dias | Anonimizar após |
| CPF/CNPJ | PII | 90 dias | Anonimizar após |
| Transaction amount | Interno | FOREVER | Preservar (sem PII) |
| Response code | Interno | FOREVER | Preservar |
| Ledger entries | Auditoria | FOREVER | Preservar (sem PII) |

### 2.2 Retention Policy

```
1. Active Period (0-90 days)
   - Merchant can query transaction details
   - PII is visible
   - Full ledger available

2. Archive Period (91 days - 1 year)
   - Merchant can still query (admin only)
   - PII is anonimized
   - Ledger is visible (no PII)

3. Deletion (after 1 year)
   - Data is deleted from production DB
   - Audit log retained (anonymized)
   - Ledger entries retained (for reconciliation)
```

### 2.3 Data Subject Request (DSR) Flow

```
1. Merchant requests data export
   POST /api/v1/data-subject/export
   Request: { merchant_id, email }

2. Forseti generates ZIP with:
   - All transactions
   - All settlements
   - All ledger entries
   - Payment receipts

3. File is encrypted + sent via secure link
   - Link expires in 7 days
   - IP restriction (optional)
   - Download logged

4. Right to Delete (anonimization)
   POST /api/v1/data-subject/forget-me
   Request: { merchant_id }

5. System schedules job:
   - PII fields are anonimized
   - Hashed values retained for reconciliation
   - Audit log shows who requested + when
   - No actual deletion (ledger immutable)
```

### 2.4 Anonimization Strategy

```
Before: PAN="4111****1111", merchant="Loja XYZ", email="contact@loja.com"
After:  PAN="XXXX****XXXX", merchant="ANON_MERCHANT_12345", email=null

Hashed: merchant_hash=SHA256("Loja XYZ"), email_hash=SHA256("contact@loja.com")
→ Can still identify if needed for legal proceedings (court order)
```

---

## 3. Critérios de Aceitação (Gherkin)

```gherkin
Feature: LGPD Data Retention

Scenario: Data expires after 90 days
  Given transaction created on 2026-01-01
    And retention policy is 90 days
  When daily cleanup runs on 2026-04-01 (91 days later)
  Then PII fields are anonimized
    And merchant can still view transaction (without PII)
    And ledger entries are intact

Scenario: Right to be forgotten
  Given merchant "Loja XYZ" with 1000 transactions
  When merchant requests DSR (delete)
  Then:
    - Schedule anonimization job
    - PII is anonimized in < 30 days
    - Merchant name → "ANON_12345"
    - Email → NULL
    - Ledger is NOT deleted (immutable)

Scenario: Data export (DSR)
  Given merchant "Loja XYZ"
  When merchant requests data export
  Then:
    - ZIP file is generated
    - Contains: transactions, settlements, ledger
    - File is encrypted
    - Download link sent via email
    - Link expires in 7 days

Scenario: Audit trail (FOREVER)
  Given a transaction with PII anonimized
  When auditor queries ledger
  Then:
    - Ledger entries are visible (no PII)
    - Timestamps preserved
    - Who anonimized + when is logged
    - Compliance team can reconstruct
```

---

## 4. Sub-tarefas

- [ ] 4.1: Define PII classification schema
- [ ] 4.2: Implement retention policies (configurable per field)
- [ ] 4.3: Daily cleanup job (anonimize expired PII)
- [ ] 4.4: Data export (ZIP generation)
- [ ] 4.5: Right to forget (anonimization scheduling)
- [ ] 4.6: Audit logging (all DSR access)
- [ ] 4.7: Email notifications (DSR confirmations)
- [ ] 4.8: Encryption at rest (S3, DB)
- [ ] 4.9: Compliance dashboard (data retention metrics)
- [ ] 4.10: LGPD-specific tests + documentation

---

## 5. Referência: RULE-FOR-04

> PII data DEVE respeitar limites de retenção (default: 90 dias).
> Solicitações de "direito ao esquecimento" devem ser processadas em < 30 dias.
> Auditoria é mantida FOREVER (sem PII).
> Ledger é imutável e inviolável.
