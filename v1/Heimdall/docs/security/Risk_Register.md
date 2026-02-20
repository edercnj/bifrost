---
id: heimdall-risk-register
title: Heimdall Risk Register
version: 1.0.0
generated_at: 2026-01-11
status: Active
---

# 📋 Heimdall Risk Register

Registro de riscos de segurança para o Heimdall Discovery Service.

---

## Riscos Ativos

| ID       | Risco                  | Probabilidade | Impacto | Score | Status     | Owner    | Mitigação              |
| :------- | :--------------------- | :------------ | :------ | :---- | :--------- | :------- | :--------------------- |
| HMD-R001 | CDN Cache Poisoning    | Baixa         | Alto    | 6     | Mitigado   | Platform | Assinatura + TTL curto |
| HMD-R002 | DDoS no Publisher      | Média         | Médio   | 6     | Mitigado   | Infra    | Rate limiting          |
| HMD-R003 | Signing Key Compromise | Muito Baixa   | Crítico | 5     | Mitigado   | Security | HSM/Vault + Rotação    |
| HMD-R004 | Seed Server Spoofing   | Baixa         | Alto    | 6     | Mitigado   | Platform | Certificate Pinning    |
| HMD-R005 | Stale Maps             | Média         | Médio   | 6     | Monitorado | SRE      | Alertas TTL            |

---

## Matriz de Risco

```
Impacto ↑
  Crítico │     │     │ R003│     │
  Alto    │     │ R001│ R004│     │
  Médio   │     │ R002│ R005│     │
  Baixo   │     │     │     │     │
  Mínimo  │     │     │     │     │
          └─────┴─────┴─────┴─────┴──→ Probabilidade
           Mín   Baixa Média Alta Mto Alta
```

---

## Histórico de Riscos

| ID       | Data       | Ação                          | Responsável   |
| :------- | :--------- | :---------------------------- | :------------ |
| HMD-R001 | 2026-01-11 | Risco identificado e mitigado | Security Team |
| HMD-R003 | 2026-01-11 | Rotação de chave implementada | Security Team |

---

## Referências

- [Heimdall_Threat_Model.md](./Threat_Model.md)
