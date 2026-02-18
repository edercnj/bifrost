# Sindri — Security Profile

> **Versão:** 2.0 | Consolidado de 5 documentos v1
> **Módulos origem:** Sindri (Infrastructure Provisioner)

## 1. Threat Model
---
# Sindri Threat Model
**Escopo:** Infrastructure Provisioner (Stamps)

## 1. Superfície de Ataque
| Superfície        | Exposição | Criticidade |
| :---------------- | :-------- | :---------- |
| Provisioning API  | Privado   | Crítica     |
| Cloud Credentials | Interno   | Crítica     |
| Terraform State   | Interno   | Crítica     |

## 2. Análise STRIDE

### Spoofing
| Vetor                  | Controle        |
| :--------------------- | :-------------- |
| Operator impersonation | MFA + OIDC      |
| Cloud API abuse        | Least privilege |

### Tampering
| Vetor            | Controle          |
| :--------------- | :---------------- |
| State corruption | Encrypted state   |
| Config injection | GitOps + approval |

### Information Disclosure
| Vetor               | Controle         |
| :------------------ | :--------------- |
| Credential exposure | Vault + rotation |
| State file leak     | Encryption + ACL |

### Elevation of Privilege
| Vetor             | Controle             |
| :---------------- | :------------------- |
| Cloud admin abuse | Maker/Checker        |
| Stamp takeover    | Multi-party approval |

## 3. PCI-DSS
- ✅ 2.2 - Secure config
- ✅ 7.2 - Access systems
- ✅ 10.2 - Admin logging

---

## 2. Threat Matrix
---
# Sindri Threat Matrix
| Ameaça           | Vetor          | Controle Primário    | Controle Secundário |
| :--------------- | :------------- | :------------------- | :------------------ |
| Credential Theft | API abuse      | Vault + short TTL    | Rotation            |
| Rogue Stamp      | Operator abuse | Multi-party approval | Audit               |
| State Tampering  | Direct access  | Encryption           | ACL                 |
| Config Injection | GitOps bypass  | Webhook validation   | Review              |

---

## 3. MITRE ATT&CK Mapping
---
# Sindri MITRE ATT&CK Matrix
| Técnica                        | ID    | Relevância | Mitigação         |
| :----------------------------- | :---- | :--------- | :---------------- |
| Cloud Infrastructure Discovery | T1580 | Alta       | Audit + alerts    |
| Cloud Service Dashboard        | T1538 | Alta       | MFA + OIDC        |
| Modify Cloud Compute           | T1578 | Crítica    | GitOps + approval |
| Unsecured Credentials          | T1552 | Crítica    | Vault + rotation  |

---

## 4. Risk Register
---
# Sindri Risk Register
| ID       | Risco              | Prob      | Impacto | Score | Mitigação            |
| :------- | :----------------- | :-------- | :------ | :---- | :------------------- |
| SIN-R001 | Cloud Cred Theft   | Baixa     | Crítico | 7     | Vault + rotation     |
| SIN-R002 | Unauthorized Stamp | Mto Baixa | Crítico | 5     | Multi-party approval |
| SIN-R003 | State Corruption   | Baixa     | Alto    | 6     | Encrypted state      |
| SIN-R004 | Config Injection   | Baixa     | Alto    | 6     | GitOps + validation  |

---

## 5. Security Checklist
---
# Sindri Security Checklist

## Infrastructure Provisioning
- [x] Multi-party approval
- [x] GitOps enforcement
- [x] Encrypted state storage
- [x] Audit trail complete

## Credentials
- [x] Cloud creds in Vault
- [x] Short TTL tokens
- [x] Rotation scheduled

## Operations
- [x] MFA for operators
- [x] Maker/Checker workflow
- [x] Change monitoring

---

**Fim do documento consolidado.**
