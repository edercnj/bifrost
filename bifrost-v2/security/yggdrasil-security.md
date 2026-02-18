# Yggdrasil — Security Profile

> **Versão:** 2.0 | Consolidado de 5 documentos v1
> **Módulos origem:** Yggdrasil (Data Platform / Sidecar)

## 1. Threat Model

---

# Yggdrasil Threat Model

**Escopo:** Data Platform (Sidecar, Store, Streamer, Cache)

## 1. Superfície de Ataque

| Superfície        | Exposição | Criticidade |
| :---------------- | :-------- | :---------- |
| Sidecar gRPC      | Localhost | Crítica     |
| YugabyteDB        | Privado   | Crítica     |
| RabbitMQ Streamer | Privado   | Alta        |
| Dragonfly Cache   | Privado   | Alta        |

## 2. Análise STRIDE

### Spoofing

| Vetor         | Controle             |
| :------------ | :------------------- |
| Sidecar falso | mTLS + SPIFFE        |
| DB hijack     | Smart Routing + mTLS |

### Tampering

| Vetor                | Controle             |
| :------------------- | :------------------- |
| Journal manipulation | Append-only + Merkle |
| SiP buffer tampering | Encryption + CRC     |
| Cache poisoning      | Proof verification   |

### Information Disclosure

| Vetor           | Controle           |
| :-------------- | :----------------- |
| Data leak       | Encryption at rest |
| Memory exposure | Secure memory      |

### Denial of Service

| Vetor          | Controle           |
| :------------- | :----------------- |
| DB overload    | Connection pooling |
| SiP exhaustion | Soft/Hard limits   |

## 3. PCI-DSS

- ✅ 3.4 - Encryption
- ✅ 6.5 - Input validation
- ✅ 10.1 - Event Journal

---

## 2. Threat Matrix

---

# Yggdrasil Threat Matrix

| Ameaça            | Vetor            | Controle Primário    | Controle Secundário |
| :---------------- | :--------------- | :------------------- | :------------------ |
| Journal Tampering | Direct DB access | Append-only + Merkle | mTLS                |
| Cache Poisoning   | Stale data       | Proof verification   | TTL                 |
| SiP Corruption    | Disk failure     | Encryption + CRC     | RAID                |
| Data Leak         | Memory dump      | Secure memory        | Encryption          |

---

## 3. MITRE ATT&CK Mapping

---

# Yggdrasil MITRE ATT&CK Matrix

| Técnica                   | ID    | Relevância | Mitigação        |
| :------------------------ | :---- | :--------- | :--------------- |
| Valid Accounts            | T1078 | Alta       | mTLS + SPIFFE    |
| Exploit Public-Facing App | T1190 | Média      | Input validation |
| Data Manipulation         | T1565 | Alta       | Merkle proofs    |
| Unsecured Credentials     | T1552 | Média      | Vault + rotation |
| Remote Services           | T1021 | Alta       | mTLS obrigatório |

---

## 4. Risk Register

---

# Yggdrasil Risk Register

| ID       | Risco               | Prob      | Impacto | Score | Mitigação          |
| :------- | :------------------ | :-------- | :------ | :---- | :----------------- |
| YGG-R001 | Journal Tampering   | Mto Baixa | Crítico | 5     | Merkle proofs      |
| YGG-R002 | SiP Buffer Overflow | Baixa     | Alto    | 6     | Hard limits        |
| YGG-R003 | Cache Poisoning     | Baixa     | Alto    | 6     | Proof verification |
| YGG-R004 | DB Unavailability   | Média     | Alto    | 7     | SiP + HA           |
| YGG-R005 | Data Leak           | Baixa     | Crítico | 7     | Encryption         |

---

## 5. Security Checklist

---

# Yggdrasil Security Checklist

## Infrastructure

- [x] mTLS on all connections
- [x] Pod Security Standards
- [x] Network Policies
- [x] Secrets via Vault

## Data Protection

- [x] Merkle proof verification
- [x] SiP encryption (AES-256)
- [x] Cache integrity checks
- [x] Append-only journal

## Monitoring

- [x] Security metrics exposed
- [x] Audit logs enabled
- [x] Anomaly detection

---

**Fim do documento consolidado.**
