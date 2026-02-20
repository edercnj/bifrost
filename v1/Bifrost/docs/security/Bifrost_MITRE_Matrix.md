# MITRE ATT&CK Matrix – Bifrost Platform

Generated: 2025-11-25

Esta matriz mapeia técnicas MITRE ATT&CK relevantes para cada componente da
arquitetura Bifrost.

---

# 1. Muninn (SDK / Edge Device)

| Categoria         | Técnica MITRE                 | ID    | Risco Aplicável                         |
| ----------------- | ----------------------------- | ----- | --------------------------------------- |
| Execution         | User Execution                | T1204 | Instalação de app modificado            |
| Persistence       | Modify System Image           | T1601 | Rooted device alterando APK             |
| Credential Access | Credential Dumping            | T1003 | Roubo de certificados leaf              |
| Defense Evasion   | Obfuscated/Encrypted Payloads | T1027 | App falso com payload criptografado     |
| Defense Evasion   | Rooting/Jailbreak             | T1548 | Escapar sandbox e acessar chave privada |
| Collection        | Input Capture                 | T1056 | Keylogging / captura de PIN             |
| Command & Control | Encrypted Channel             | T1573 | Canal malicioso disfarçado              |

---

# 2. Huginn (Orquestrador de Pagamentos)

| Categoria            | Técnica MITRE                      | ID        | Risco Aplicável                 |
| -------------------- | ---------------------------------- | --------- | ------------------------------- |
| Initial Access       | Valid Accounts                     | T1078     | Credenciais expostas via DevOps |
| Execution            | Command Execution                  | T1059     | Injeção via payload ISO8583     |
| Persistence          | Web Shell                          | T1505.003 | Web shell em endpoints HTTP     |
| Privilege Escalation | Abuse Elevation Controls           | T1548     | Configuração incorreta de pod   |
| Defense Evasion      | Indicator Removal                  | T1070     | Manipulação de logs             |
| Collection           | Data from Information Repositories | T1213     | Coleta de dados de merchants    |
| Impact               | Service Stop                       | T1489     | Derrubar Huginn via overload    |

---

# 3. Yggdrasil Sidecar (Data Plane)

| Categoria         | Técnica MITRE                         | ID    | Risco Aplicável              |
| ----------------- | ------------------------------------- | ----- | ---------------------------- |
| Execution         | Exploitation for Privilege Escalation | T1068 | RCE no sidecar               |
| Credential Access | Steal Application Access Tokens       | T1528 | Roubo de SA Token            |
| Defense Evasion   | Disable Security Tools                | T1562 | Desativar seccomp/AppArmor   |
| Collection        | Query Database                        | T1505 | Consultas diretas ao DB      |
| Impact            | Data Manipulation                     | T1565 | Alterar projeções / journal  |
| Impact            | Inhibit System Recovery               | T1490 | Corromper SiP durante falhas |

---

# 4. Heimdall (Distribuição de Topologia)

| Categoria         | Técnica MITRE                 | ID        | Risco Aplicável                         |
| ----------------- | ----------------------------- | --------- | --------------------------------------- |
| Initial Access    | Drive-by Compromise           | T1189     | CDN envenenada                          |
| Defense Evasion   | Signed Binary Proxy Execution | T1218     | Manifesto malicioso assinado falsamente |
| Credential Access | Credentials in Files          | T1552     | Vazamento da chave de assinatura        |
| Command & Control | Traffic Manipulation          | T1565.002 | ATAQUE MITM em topologia                |

---

# 5. Svalinn (PKI / CA / Assinaturas)

| Categoria         | Técnica MITRE                    | ID        | Risco Aplicável                  |
| ----------------- | -------------------------------- | --------- | -------------------------------- |
| Credential Access | Private Keys                     | T1552.004 | Comprometimento da CA            |
| Persistence       | Modify Authentication Process    | T1556     | Emissão de certificados falsos   |
| Impact            | Data Manipulation                | T1565     | Alterar cadeia Root/Intermediate |
| Exfiltration      | Exfiltrate via Encrypted Channel | T1041     | Furto de shards Shamir           |

---

# 6. Brokkr (Operator Cell)

| Categoria       | Técnica MITRE                         | ID    | Risco Aplicável            |
| --------------- | ------------------------------------- | ----- | -------------------------- |
| Execution       | Exploitation for Privilege Escalation | T1068 | RCE no operator            |
| Persistence     | Implant Internal Image                | T1525 | CRDs maliciosos            |
| Defense Evasion | Masquerading                          | T1036 | CRD fingindo ser legítimo  |
| Impact          | Resource Hijacking                    | T1496 | Criar Cells para mineração |

---

# 7. Sindri (Provisionamento Multi-Cloud)

| Categoria            | Técnica MITRE            | ID    | Risco Aplicável               |
| -------------------- | ------------------------ | ----- | ----------------------------- |
| Initial Access       | Cloud Credentials        | T1528 | Roubo de chaves AWS/Azure/GCP |
| Execution            | Cloud API Abuse          | T1609 | Criar infraestrutura indevida |
| Privilege Escalation | IAM Privilege Escalation | T1098 | Escalada via permissões cloud |
| Impact               | Modify Cloud Compute     | T1578 | Desvio de recursos            |

---

# 8. YugabyteDB (Banco Distribuído)

| Categoria         | Técnica MITRE             | ID        | Risco Aplicável                      |
| ----------------- | ------------------------- | --------- | ------------------------------------ |
| Persistence       | Database Implant          | T1505.001 | Injeção de extensões maliciosas      |
| Credential Access | Valid Accounts            | T1078     | Credenciais de cluster comprometidas |
| Impact            | Data Destruction          | T1485     | Apagamento de tablets                |
| Impact            | Data Encrypted for Impact | T1486     | Ransomware no cluster                |

---

# 9. Infraestrutura (K8s / Network / Stamps)

| Categoria       | Técnica MITRE                      | ID    | Risco Aplicável                      |
| --------------- | ---------------------------------- | ----- | ------------------------------------ |
| Initial Access  | Exploit Public-Facing Applications | T1190 | Ataque ao gateway                    |
| Persistence     | Kubernetes Backdoor                | T1556 | Mutating admission control malicioso |
| Defense Evasion | Disable Security Tools             | T1562 | Desativação de CNI/firewall          |
| Impact          | Network Denial of Service          | T1498 | DDoS multi-stamp                     |
