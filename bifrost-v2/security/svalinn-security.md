# Svalinn — Security Profile

> **Versão:** 2.0 | Consolidado de 5 documentos v1
> **Módulos origem:** Svalinn (PKI Authority)

## 1. Threat Model
---
# Svalinn Threat Model
**Escopo:** PKI Authority & Consensus Authority (PoA)

## 1. Superfície de Ataque
| Superfície       | Exposição | Criticidade |
| :--------------- | :-------- | :---------- |
| Vault PKI Engine | Interno   | Crítica     |
| gRPC Sign API    | Privado   | Crítica     |
| CRL Distribution | Público   | Alta        |

## 2. Análise STRIDE

### Spoofing
| Vetor              | Controle            |
| :----------------- | :------------------ |
| CA impersonation   | Offline Root CA     |
| Validator spoofing | Hardware-bound keys |

### Tampering
| Vetor               | Controle         |
| :------------------ | :--------------- |
| Certificate forging | HSM protection   |
| CRL manipulation    | Signature + Hash |

### Repudiation
| Vetor             | Controle            |
| :---------------- | :------------------ |
| Unsigned issuance | Audit log (WORM)    |
| Key ceremony      | Multi-party witness |

### Information Disclosure
| Vetor              | Controle                |
| :----------------- | :---------------------- |
| Private key leak   | HSM/Vault storage       |
| Shamir share theft | Geographic distribution |

### Denial of Service
| Vetor          | Controle              |
| :------------- | :-------------------- |
| Sign API flood | Rate limiting         |
| Vault sealed   | Multi-operator unseal |

### Elevation of Privilege
| Vetor          | Controle           |
| :------------- | :----------------- |
| Operator abuse | Quorum requirement |
| Vault breach   | Shamir threshold   |

## 3. PCI-DSS
- ✅ 3.5 - Key management
- ✅ 8.2.1 - Strong auth
- ✅ 10.5 - Secure logs

---

## 2. Threat Matrix
---
# Svalinn Threat Matrix
| Ameaça         | Vetor          | Controle Primário  | Controle Secundário |
| :------------- | :------------- | :----------------- | :------------------ |
| CA Compromise  | Key theft      | Offline Root + HSM | Shamir (3/5)        |
| Cert Forgery   | API abuse      | RBAC + Audit       | Rate limiting       |
| CRL Tampering  | Man-in-middle  | Signature          | Hash verification   |
| Operator Abuse | Insider threat | Quorum             | WORM logging        |

---

## 3. MITRE ATT&CK Mapping
---
# Svalinn MITRE ATT&CK Matrix
| Técnica               | ID    | Relevância | Mitigação       |
| :-------------------- | :---- | :--------- | :-------------- |
| Valid Accounts        | T1078 | Crítica    | Quorum + MFA    |
| Unsecured Credentials | T1552 | Crítica    | HSM + Shamir    |
| Forge Web Credentials | T1606 | Alta       | Offline Root CA |
| Modify Authentication | T1556 | Alta       | Audit + WORM    |
| Steal Certificates    | T1649 | Crítica    | Hardware-bound  |

---

## 4. Risk Register
---
# Svalinn Risk Register
| ID       | Risco                 | Prob      | Impacto | Score | Mitigação             |
| :------- | :-------------------- | :-------- | :------ | :---- | :-------------------- |
| SVA-R001 | Root CA Compromise    | Mto Baixa | Crítico | 5     | Offline + Shamir      |
| SVA-R002 | Int CA Compromise     | Mto Baixa | Crítico | 5     | HSM + rotation        |
| SVA-R003 | Vault Sealed          | Baixa     | Alto    | 6     | Multi-operator unseal |
| SVA-R004 | CRL Stale             | Média     | Alto    | 7     | Monitoring + alerts   |
| SVA-R005 | Unauthorized Issuance | Mto Baixa | Crítico | 5     | RBAC + Audit          |

---

## 5. Security Checklist
---
# Svalinn Security Checklist

## PKI Security
- [x] Root CA offline (air-gapped)
- [x] Intermediate CA in HSM/Vault
- [x] Shamir (3/5) for unseal
- [x] Key rotation scheduled

## Operations
- [x] RBAC for all operations
- [x] WORM audit logging
- [x] Multi-party approval
- [x] CRL freshness monitoring

## Infrastructure
- [x] mTLS on all connections
- [x] Network isolation
- [x] Pod Security Standards

---

**Fim do documento consolidado.**
