---
id: heimdall-threat-matrix
title: Heimdall Threat Matrix
version: 1.0.0
generated_at: 2026-01-11
status: Complete
---

# ⚔️ Heimdall Threat Matrix

Matriz de ameaças e controles para o Heimdall Discovery Service.

---

## Matriz de Ameaças vs Controles

| Ameaça            | Vetor         | Ativo Alvo     | Controle Primário   | Controle Secundário | Detecção            |
| :---------------- | :------------ | :------------- | :------------------ | :------------------ | :------------------ |
| Map Spoofing      | CDN Poisoning | Topology Maps  | Assinatura ECDSA    | Hash SHA-256        | Alertas de anomalia |
| Man-in-the-Middle | DNS Hijacking | SDK Connection | Certificate Pinning | DNSSEC              | TLS errors          |
| DDoS              | Volumetric    | CDN/Publisher  | WAF/Shield          | Rate Limiting       | Traffic baseline    |
| Key Theft         | Vault Breach  | Signing Key    | HSM Protection      | Key Rotation        | Audit logs          |
| Stale Data        | Cache Issues  | Old Maps       | TTL Enforcement     | Cache Purge         | Freshness check     |
| Insider Threat    | Admin Abuse   | Map Content    | mTLS + RBAC         | Audit Trail         | Anomaly detection   |

---

## Severidade por Ameaça

| Ameaça       | Confidencialidade | Integridade | Disponibilidade | Total       |
| :----------- | :---------------- | :---------- | :-------------- | :---------- |
| Map Spoofing | Baixo             | **Crítico** | Alto            | **Crítico** |
| MITM         | Médio             | **Alto**    | Baixo           | **Alto**    |
| DDoS         | Baixo             | Baixo       | **Alto**        | **Médio**   |
| Key Theft    | **Alto**          | **Crítico** | Médio           | **Crítico** |
| Stale Data   | Baixo             | Médio       | Médio           | **Médio**   |

---

## Referências

- [Heimdall_Threat_Model.md](./Threat_Model.md)
- [Heimdall_MITRE_Matrix.md](./MITRE_Matrix.md)
