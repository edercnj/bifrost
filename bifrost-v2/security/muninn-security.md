# Muninn — Security Profile

> **Versão:** 2.0 | Consolidado de 5 documentos v1
> **Módulos origem:** Muninn (Client SDK)

## 1. Threat Model

---

# Muninn Threat Model

**Escopo:** Client SDK (Mobile, PoS, Backend)

## 1. Superfície de Ataque

| Superfície     | Exposição | Criticidade |
| :------------- | :-------- | :---------- |
| Device Storage | Local     | Crítica     |
| Network Comms  | Internet  | Crítica     |
| Secure Enclave | Hardware  | Crítica     |

## 2. Análise STRIDE

### Spoofing

| Vetor          | Controle            |
| :------------- | :------------------ |
| Device cloning | Hardware-bound keys |
| MITM attack    | Certificate pinning |
| Rooted device  | Attestation check   |

### Tampering

| Vetor             | Controle           |
| :---------------- | :----------------- |
| App modification  | Code signing       |
| Request tampering | Payload signature  |
| Map poisoning     | ECDSA verification |

### Information Disclosure

| Vetor            | Controle       |
| :--------------- | :------------- |
| Key extraction   | Secure Enclave |
| Memory dump      | Obfuscation    |
| Traffic sniffing | mTLS           |

### Denial of Service

| Vetor         | Controle          |
| :------------ | :---------------- |
| Network block | Fallback cells    |
| Battery drain | Efficient polling |

## 3. PCI-DSS

- ✅ 3.2 - No PAN storage
- ✅ 4.1 - Strong crypto
- ✅ 9.9 - Device protection

---

## 2. Threat Matrix

---

# Muninn Threat Matrix

| Ameaça         | Vetor               | Controle Primário | Controle Secundário |
| :------------- | :------------------ | :---------------- | :------------------ |
| Key Theft      | Memory dump         | Secure Enclave    | Obfuscation         |
| MITM           | DNS spoofing        | Cert Pinning      | mTLS                |
| App Clone      | Reverse engineering | Code signing      | Anti-tamper         |
| Root/Jailbreak | Device mod          | Attestation       | Runtime checks      |

---

## 3. MITRE ATT&CK Mapping

---

# Muninn MITRE ATT&CK Matrix

| Técnica                    | ID    | Relevância | Mitigação           |
| :------------------------- | :---- | :--------- | :------------------ |
| Credential Access          | T1552 | Alta       | Secure Enclave      |
| Man-in-the-Middle          | T1557 | Alta       | Certificate Pinning |
| Application Layer Protocol | T1071 | Alta       | mTLS                |
| Input Capture              | T1056 | Média      | Secure keyboard     |
| Software Discovery         | T1518 | Média      | Anti-tamper         |

---

## 4. Risk Register

---

# Muninn Risk Register

| ID       | Risco          | Prob      | Impacto | Score | Mitigação                  |
| :------- | :------------- | :-------- | :------ | :---- | :------------------------- |
| MUN-R001 | Key Extraction | Mto Baixa | Crítico | 5     | Secure Enclave             |
| MUN-R002 | MITM Attack    | Baixa     | Crítico | 7     | Certificate Pinning        |
| MUN-R003 | App Tampering  | Média     | Alto    | 7     | Code signing + anti-tamper |
| MUN-R004 | Rooted Device  | Alta      | Alto    | 8     | Attestation check          |
| MUN-R005 | Map Spoofing   | Baixa     | Alto    | 6     | ECDSA verification         |

---

## 5. Security Checklist

---

# Muninn Security Checklist

## Device Security

- [x] Secure Enclave for keys
- [x] Certificate Pinning
- [x] Rooted device detection
- [x] Anti-tamper protection

## Network

- [x] mTLS for all connections
- [x] Map signature verification
- [x] Fallback cell handling

## Code Protection

- [x] Code signing
- [x] Obfuscation
- [x] Runtime integrity checks

---

**Fim do documento consolidado.**
