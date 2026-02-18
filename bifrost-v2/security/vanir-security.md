# Vanir, Mimir & Heimdall — Security Profile

> **Versão:** 2.0 | Consolidado de 15 documentos v1
> **Módulos origem:** Vanir (Payment Protocols), Mimir (Protocol Data), Heimdall (Topology Publishing)

---

## Vanir — Security Profile

### 1. Threat Model
---
# Vanir Threat Model
**Escopo:** Payment Protocol Gateway

## 1. Superfície de Ataque
| Superfície        | Exposição | Criticidade |
| :---------------- | :-------- | :---------- |
| gRPC API          | Privado   | Crítica     |
| Protocol Handlers | Interno   | Crítica     |
| MCC Routing       | Interno   | Alta        |

## 2. Análise STRIDE

### Spoofing
| Vetor                | Controle            |
| :------------------- | :------------------ |
| Protocol injection   | mTLS + SPIFFE       |
| MCC database abuse   | Signature + Hash    |

### Tampering
| Vetor            | Controle          |
| :--------------- | :---------------- |
| Routing rules    | Immutable configs  |
| Fee calculation  | Cryptographic sign |

### Elevation of Privilege
| Vetor             | Controle       |
| :---------------- | :------------- |
| Operator abuse    | RBAC + audit   |
| Protocol override | Gatekeeper OPA |

## 3. PCI-DSS
- ✅ 2.2 - Secure config
- ✅ 6.4 - Change control
- ✅ 10.2 - Admin logging

---

### 2. Threat Matrix
---
# Vanir Threat Matrix
| Ameaça           | Vetor           | Controle Primário     | Controle Secundário |
| :--------------- | :-------------- | :-------------------- | :------------------ |
| Protocol Abuse   | Rogue message   | mTLS + validation     | Signature           |
| Route Hijacking  | MCC tampering   | Immutable routing     | Audit               |
| Fee Manipulation | Config access   | Cryptographic sign    | Review              |
| Operator Abuse   | Insider threat  | RBAC + MFA            | Monitoring          |

---

### 3. MITRE ATT&CK Mapping
---
# Vanir MITRE ATT&CK Matrix
| Técnica               | ID    | Relevância | Mitigação        |
| :-------------------- | :---- | :--------- | :--------------- |
| Valid Accounts        | T1078 | Alta       | mTLS + SPIFFE    |
| Modify Configuration  | T1642 | Alta       | Immutable config |
| Data Manipulation     | T1565 | Alta       | Signature        |
| Account Manipulation  | T1098 | Média      | Audit logs       |

---

### 4. Risk Register
---
# Vanir Risk Register
| ID       | Risco              | Prob      | Impacto | Score | Mitigação              |
| :------- | :----------------- | :-------- | :------ | :---- | :--------------------- |
| VAR-R001 | Protocol Abuse     | Baixa     | Crítico | 7     | mTLS + validation      |
| VAR-R002 | Route Hijacking    | Muito Bx  | Crítico | 5     | Immutable routing      |
| VAR-R003 | Fee Manipulation   | Baixa     | Alto    | 6     | Cryptographic sign     |
| VAR-R004 | Operator Abuse     | Muito Bx  | Crítico | 5     | RBAC + MFA             |

---

### 5. Security Checklist
---
# Vanir Security Checklist

## Protocol Security
- [x] mTLS on all gRPC calls
- [x] Protocol validation rules
- [x] Signature verification
- [x] RBAC for protocol access

## Operations
- [x] MFA for operators
- [x] Audit trail complete
- [x] Change approval workflow
- [x] Configuration immutability

## Monitoring
- [x] Protocol anomalies detected
- [x] Routing audit logs
- [x] Fee calculation monitoring

---

## Mimir — Security Profile

### 1. Threat Model
---
# Mimir Threat Model
**Escopo:** Payment Protocol Data Manager

## 1. Superfície de Ataque
| Superfície     | Exposição | Criticidade |
| :------------- | :-------- | :---------- |
| BIN Database   | Privado   | Crítica     |
| CAPK Storage   | Privado   | Crítica     |
| Config Service | Privado   | Alta        |

## 2. Análise STRIDE

### Spoofing
| Vetor              | Controle       |
| :----------------- | :------------- |
| Data source spoof  | mTLS + SPIFFE  |
| Config tampering   | Signature      |

### Tampering
| Vetor                | Controle          |
| :------------------- | :---------------- |
| BIN table tampering  | Hash chains       |
| CAPK corruption      | Encryption        |
| Protocol config hack | GitOps validation |

### Information Disclosure
| Vetor              | Controle         |
| :----------------- | :--------------- |
| CAPK exposure      | Encryption       |
| Config file leak   | Access control   |

### Elevation of Privilege
| Vetor        | Controle            |
| :----------- | :------------------ |
| Admin abuse  | RBAC + audit        |
| Data access  | Fine-grained ACLs   |

## 3. PCI-DSS
- ✅ 3.4 - Data protection
- ✅ 6.5 - Input validation
- ✅ 10.1 - Event journal

---

### 2. Threat Matrix
---
# Mimir Threat Matrix
| Ameaça          | Vetor          | Controle Primário    | Controle Secundário |
| :-------------- | :------------- | :------------------- | :------------------ |
| BIN Tampering   | Direct access  | Hash chains          | mTLS                |
| CAPK Corruption | Disk failure   | Encryption + backup  | Redundancy          |
| Config Drift    | Config access  | GitOps + audit       | Review              |
| Data Leak       | Unauthorized   | Encryption at rest   | RBAC                |

---

### 3. MITRE ATT&CK Mapping
---
# Mimir MITRE ATT&CK Matrix
| Técnica              | ID    | Relevância | Mitigação     |
| :------------------- | :---- | :--------- | :------------ |
| Valid Accounts       | T1078 | Alta       | mTLS + SPIFFE |
| Data Manipulation    | T1565 | Alta       | Hash chains   |
| Account Manipulation | T1098 | Média      | Audit logs    |

---

### 4. Risk Register
---
# Mimir Risk Register
| ID       | Risco               | Prob      | Impacto | Score | Mitigação              |
| :------- | :------------------ | :-------- | :------ | :---- | :--------------------- |
| MIM-R001 | Protocol Corruption | Mto Baixa | Crítico | 5     | Signature verification |
| MIM-R002 | BIN Table Tampering | Baixa     | Alto    | 6     | Hash chains            |
| MIM-R003 | Config Drift        | Média     | Médio   | 5     | GitOps + audit         |
| MIM-R004 | CAPK Exposure       | Baixa     | Alto    | 6     | Encryption at rest     |

---

### 5. Security Checklist
---
# Mimir Security Checklist

## Infrastructure
- [x] mTLS on all connections
- [x] Pod Security Standards
- [x] Network Policies
- [x] Secrets via Vault

## Data Protection
- [x] CAPK encryption at rest
- [x] BIN table hash chains
- [x] Change audit trail

## Monitoring
- [x] Config sync monitoring
- [x] Anomaly detection
- [x] Audit logs

---

## Heimdall — Security Profile

### 1. Threat Model
---
# Heimdall Threat Model
**Escopo:** Topology Discovery & Publishing Service

## 1. Superfície de Ataque
| Superfície         | Exposição | Criticidade |
| :----------------- | :-------- | :---------- |
| Discovery API      | Público   | Crítica     |
| Map Publishing     | CDN       | Crítica     |
| Seed Server List   | Público   | Alta        |

## 2. Análise STRIDE

### Spoofing
| Vetor                   | Controle                |
| :---------------------- | :---------------------- |
| Rogue seed server       | Certificate Pinning     |
| Fake topology discovery | mTLS + signature        |

### Tampering
| Vetor            | Controle            |
| :--------------- | :------------------ |
| Map corruption   | ECDSA signature     |
| Cache poisoning  | Hash verification   |

### Repudiation
| Vetor              | Controle      |
| :----------------- | :------------ |
| Map publication    | Signed digest |
| Seed server change | Audit log     |

### Information Disclosure
| Vetor           | Controle        |
| :-------------- | :-------------- |
| Topology leak   | DDoS protection |
| Signing key     | HSM protection  |

### Denial of Service
| Vetor               | Controle           |
| :------------------ | :----------------- |
| CDN flood           | Rate limiting      |
| Map invalidation    | Backup distribution|

### Elevation of Privilege
| Vetor                | Controle              |
| :------------------ | :-------------------- |
| Key compromise      | HSM + rotation        |
| Map publication     | Signature + approval  |

## 3. PCI-DSS
- ✅ 2.2 - Secure config
- ✅ 6.5 - Input validation
- ✅ 10.5 - Secure logs

---

### 2. Threat Matrix
---
# Heimdall Threat Matrix
| Ameaça               | Vetor            | Controle Primário     | Controle Secundário |
| :------------------- | :--------------- | :-------------------- | :------------------ |
| CDN Cache Poisoning  | Stale data       | Signature + short TTL | Verification        |
| DDoS Publisher       | Network flood    | Rate limiting         | Multi-CDN           |
| Signing Key Leak     | Key theft        | HSM + Vault + rotate  | Audit               |
| Topology Tampering   | Man-in-middle    | ECDSA signature       | Hash verify         |
| Stale Map Serving    | Config drift     | Monitoring + alerts   | Manual checks       |

---

### 3. MITRE ATT&CK Mapping
---
# Heimdall MITRE ATT&CK Matrix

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

---

### 4. Risk Register
---
# Heimdall Risk Register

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

---

### 5. Security Checklist
---
# Heimdall Security Checklist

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

---

**Fim do documento consolidado.**
