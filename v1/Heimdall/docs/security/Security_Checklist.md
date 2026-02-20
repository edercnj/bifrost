---
id: heimdall-security-checklist
title: Heimdall Security Checklist
version: 1.0.0
generated_at: 2026-01-11
status: Active
---

# ✅ Heimdall Security Checklist

Checklist de segurança para deploy e operação do Heimdall.

---

## 1. Infraestrutura

- [x] mTLS habilitado em todas as conexões internas
- [x] RBAC configurado para acesso ao MinIO
- [x] Network Policies aplicadas
- [x] Pod Security Standards (restricted)
- [x] Secrets gerenciados via Vault

## 2. Aplicação

- [x] Assinatura de mapas com ECDSA P-256
- [x] Validação de entrada em APIs
- [x] Rate limiting configurado
- [x] Logs estruturados habilitados
- [x] Health checks implementados

## 3. CDN/Edge

- [x] WAF rules ativas
- [x] DDoS protection habilitado
- [x] Cache TTL configurado (≤5min)
- [x] HTTPS enforced
- [x] HSTS habilitado

## 4. Monitoramento

- [x] Métricas de segurança expostas
- [x] Alertas de anomalia configurados
- [x] Audit logs habilitados
- [x] Tracing distribuído ativo
- [x] Dashboard de segurança

## 5. Operações

- [x] Runbook de incidentes documentado
- [x] Rotação de chaves planejada
- [x] Backup de configurações
- [x] Procedimento de rollback testado
- [x] Acesso privilegiado auditado

---

## Verificação Periódica

| Item                 | Frequência | Último Check | Responsável |
| :------------------- | :--------- | :----------- | :---------- |
| Signing Key Rotation | Mensal     | 2026-01-11   | Security    |
| Certificate Renewal  | 90 dias    | 2026-01-11   | Platform    |
| Access Review        | Trimestral | 2026-01-11   | Security    |
| Penetration Test     | Anual      | 2025-12-01   | Security    |

---

## Referências

- [Heimdall_Threat_Model.md](./Threat_Model.md)
