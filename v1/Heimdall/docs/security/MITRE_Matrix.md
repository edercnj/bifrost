---
id: heimdall-mitre-matrix
title: Heimdall MITRE ATT&CK Matrix
version: 1.0.0
generated_at: 2026-01-11
status: Complete
---

# 🎯 Heimdall MITRE ATT&CK Matrix

Mapeamento de técnicas MITRE ATT&CK relevantes para o Heimdall Discovery Service.

---

## 1. Matriz de Técnicas

### 1.1 Initial Access

| Técnica                           | ID    | Relevância | Mitigação               |
| :-------------------------------- | :---- | :--------- | :---------------------- |
| Valid Accounts                    | T1078 | Alta       | mTLS + SPIFFE           |
| Exploit Public-Facing Application | T1190 | Média      | WAF + Rate Limit        |
| Supply Chain Compromise           | T1195 | Baixa      | Assinatura de artefatos |

### 1.2 Execution

| Técnica                           | ID    | Relevância | Mitigação            |
| :-------------------------------- | :---- | :--------- | :------------------- |
| Command and Scripting Interpreter | T1059 | Baixa      | Read-only filesystem |
| Container Administration Command  | T1609 | Média      | RBAC estrito         |

### 1.3 Persistence

| Técnica                | ID    | Relevância | Mitigação     |
| :--------------------- | :---- | :--------- | :------------ |
| Account Manipulation   | T1098 | Média      | Audit logs    |
| Implant Internal Image | T1525 | Baixa      | Image signing |

### 1.4 Defense Evasion

| Técnica                             | ID    | Relevância | Mitigação         |
| :---------------------------------- | :---- | :--------- | :---------------- |
| Masquerading                        | T1036 | Média      | Hash verification |
| Modify Cloud Compute Infrastructure | T1578 | Baixa      | GitOps + approval |

### 1.5 Credential Access

| Técnica                        | ID    | Relevância | Mitigação                |
| :----------------------------- | :---- | :--------- | :----------------------- |
| Unsecured Credentials          | T1552 | Média      | Vault + Secrets rotation |
| Steal Application Access Token | T1528 | Média      | Short-lived tokens       |

### 1.6 Lateral Movement

| Técnica              | ID    | Relevância | Mitigação           |
| :------------------- | :---- | :--------- | :------------------ |
| Remote Services      | T1021 | Alta       | mTLS obrigatório    |
| Taint Shared Content | T1080 | Média      | Assinatura de mapas |

### 1.7 Impact

| Técnica           | ID    | Relevância | Mitigação         |
| :---------------- | :---- | :--------- | :---------------- |
| Data Manipulation | T1565 | Alta       | Assinatura + Hash |
| Service Stop      | T1489 | Média      | Multi-CDN         |
| Defacement        | T1491 | Baixa      | Imutabilidade     |

---

## 2. Controles por Camada

```
┌─────────────────────────────────────────────────────────────┐
│                    CAMADA DE REDE                           │
│  • WAF (Cloudflare) • Rate Limiting • DDoS Protection       │
├─────────────────────────────────────────────────────────────┤
│                   CAMADA DE IDENTIDADE                      │
│  • mTLS • SPIFFE ID • Certificate Pinning                   │
├─────────────────────────────────────────────────────────────┤
│                   CAMADA DE DADOS                           │
│  • Assinatura ECDSA • Hash SHA-256 • Imutabilidade MinIO    │
├─────────────────────────────────────────────────────────────┤
│                   CAMADA DE APLICAÇÃO                       │
│  • RBAC • Audit Logs • Read-only filesystem                 │
└─────────────────────────────────────────────────────────────┘
```

---

## 3. Referências

- [MITRE ATT&CK for Cloud](https://attack.mitre.org/matrices/enterprise/cloud/)
- [Heimdall_Threat_Model.md](./Threat_Model.md)
