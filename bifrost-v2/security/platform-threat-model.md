# Bifrost Platform — Security Profile

> **Versão:** 2.0 | Consolidado de 5 documentos v1
> **Módulos origem:** Bifrost (Platform Core)

## 1. Threat Model

---

# Bifrost Threat Model – Modelagem Completa de Ameaças

**Especialista:** Cyber Security / Pagamentos
**Escopo:** Muninn, Huginn, Yggdrasil, Heimdall, Brokkr, Sindri, Svalinn,
Infraestrutura e Fluxos de Pagamento

---

## 1. Visão Geral da Arquitetura

A plataforma **Bifrost** é composta por um ecossistema de serviços altamente
distribuídos, alinhado a Zero Trust, mTLS universal, event sourcing, PKI
própria, multi‑cloud e multi‑tenant.

Componentes avaliados:

- **Muninn** – SDK / app do merchant, opera na borda.
- **Huginn** – Orquestrador stateless de pagamentos.
- **Yggdrasil Sidecar** – Data plane crítico: caching, routing, journal e SiP.
- **Heimdall** – Distribuição segura de topologia via CDN.
- **Svalinn** – PKI global (Root Offline + CA intermediária).
- **Brokkr** – Operator que cria infraestrutura das Cells.
- **Sindri** – Provisionamento global de Stamps multi‑cloud.
- **YugabyteDB** – Banco distribuído multi‑região.

Cada bloco analisa ameaças usando **STRIDE**, **OWASP**, **MITRE ATT&CK**,
**PCI-DSS** e práticas de redes de pagamento.

---

## 2. Metodologia de Modelagem

Metodologia utilizada:

- **STRIDE** para analisar classes de ameaça.
- **Attack Surface Mapping** para cada componente.
- **Attack Trees** para ataques críticos de fraude ou tomada de infraestrutura.
- **Análise PCI** para riscos em dados sensíveis.
- **Zero Trust Review** para fluxos de autenticação.

---

## 3. STRIDE – Ameaças por Categoria

---

### 3.1 S — Spoofing (Falsificação de Identidade)

#### 3.1.1 Vetores Identificados

- Roubo/clone do app Muninn.
- Certificado do dispositivo comprometido.
- Tentativa de inserir Huginn ou Sidecar falso.
- Envenenamento do mapa de topologia do Heimdall.
- Seed Nodes falsos fornecendo topologia maliciosa.

#### 3.1.2 Controles Existentes

- mTLS obrigatório para todos os fluxos.
- Certificados emitidos pelo **Svalinn**, chaves privadas no **Secure Enclave**.
- Assinatura ECDSA dos mapas Heimdall.
- Validação dupla (kid + hash + assinatura).
- Autenticação intra-pod com Service Accounts.

#### 3.1.3 Recomendações

- Certificate Pinning
  forte no Muninn.
- Certificados do SDK com validade curta (24–48h).
- Validação cruzada "device fingerprint → certificate".
- Svalinn deve emitir leaf certificates bound to hardware ID.

---

### 3.2 T — Tampering (Manipulação)

#### 3.2.1 Vetores Identificados

- Alteração maliciosa de eventos no journal.
- Manipulação do buffer SiP durante falhas.
- Poisoning de CRDs utilizados pelo Brokkr/Sindri.
- Modificação de tópicos do Heimdall na CDN.
- Alteração da topologia global.

#### 3.2.2 Controles Existentes

- Event Sourcing com _append-only_.
- Hash encadeado dos eventos (sequencing).
- Assinatura dos mapas Heimdall.
- SiP armazenado em PVC criptografado.
- CRDs imutáveis via GitOps.

#### 3.2.3 Recomendações

- Journaling com hashing Merkle por transação.
- Integrity Monitoring automático nos LocalPV.
- OPA Gatekeeper bloqueando mudanças indevidas de CRDs.
- WORM logging para eventos críticos.

---

### 3.3 R — Repudiation (Negação de autoria)

#### 3.3.1 Vetores Identificados

- Operações administrativas sem auditoria completa.
- Falta de trilha forte no Svalinn / assinatura de certificados.
- Falta de trilha em decisões do Sindri.

#### 3.3.2 Controles Existentes

- Logs estruturados no YugabyteDB para PKI.
- Auditoria em eventos de pagamento (imutáveis).

#### 3.3.3 Recomendações

- Auditoria End-to-End com assinatura digital.
- Centralização dos logs críticos em armazenamento WORM.
- Webhooks de auditoria do K8s.

---

### 3.4 I — Information Disclosure (Exposição de dados)

#### 3.4.1 Vetores Identificados

- Vazamento de chaves privadas do SDK.
- Exposição de card data – embora o pan_token seja opaco.
- Coleta indevida de logs contendo dados sensíveis no Sidecar.
- Exposição dos endpoints de adquirentes (ISO8583) para atacantes.

#### 3.4.2 Controles Existentes

- pan_token criptografado E2EE.
- Nenhum sistema interno enxerga PAN/CVV.
- mTLS obrigado em todo o tráfego interno.
- Minimização de dados.

#### 3.4.3 Recomendações

- Classificação automática de logs (Data Loss Prevention).
- Criptografia adicional nos LocalPV (LUKS + key rotation).
- Monitoramento de acesso via eBPF para Sidecar e YB.

---

### 3.5 D — Denial of Service (DoS)

#### 3.5.1 Vetores Identificados

- DDoS no Huginn (API exposta).
- Flood de requisições no Sidecar → saturação do pool.
- DDoS no Heimdall afetando mapas.
- DDoS no Svalinn durante emissão/rotação de certificados.

#### 3.5.2 Controles Existentes

- Seed Node com jitter → anti‑thundering herd.
- Pool fixo no Sidecar.
- Client Side Load Balancing (CSLB).
- Multi‑CDN para Heimdall.

#### 3.5.3 Recomendações

- Rate Limit per MerchantID no Huginn.
- Cloudflare + AWS Shield Advanced.
- Circuit Breaker no SDK (timeout e fallback controlado).
- Limitar chamadas /sign do Svalinn por dispositivo.

---

### 3.6 E — Elevation of Privilege (Escalada de privilégios)

#### 3.6.1 Vetores Identificados

- Comprometimento de Sidecar → acesso direto ao banco.
- Service Accounts com permissões muito amplas.
- Injeção no Brokkr que cria Cells falsas.
- Comprometimento do Sindri → criação de Stamps falsos.

#### 3.6.2 Controles Existentes

- Least Privilege estrito no Sidecar.
- RBAC rígido para Brokkr/Sindri.
- Execução não-root em todos os componentes.

#### 3.6.3 Recomendações

- PodSecurity Standards (restricted).
- AppArmor / Seccomp para o Sidecar.
- Autorização via OPA para ações críticas do Sindri.
- Multi‑party approval para provisão de Stamps.

## 4. Superfícies de Ataque por Componente

### 4.1 Muninn (SDK)

#### 4.1.1 Ameaças

- Reverse engineering.
- Ataque MITM no canal inicial.
- Manipulação do mapa do Heimdall.
- Roubo de certificado (rooted device).

#### 4.1.2 Controles

- Secure Enclave para chaves privadas.
- Pinning de certificados do Svalinn.
- Anti-tamper / anti-debug.
- TLS 1.3 + PFS.

#### 4.1.3 Recomendações

- Confirmação dupla de topologia (hash + assinatura).
- Revogação automática de certificados comprometidos.

---

### 4.2 Heimdall

#### 4.2.1 Ameaças

- Poisoning da CDN.
- Clonagem da chave de assinatura.
- Alteração maliciosa do manifest.

#### 4.2.2 Controles

- Assinatura ECDSA.
- CDN Multi‑Region.
- Seed Node fixos com pinning.

#### 4.2.3 Recomendações

- Rotação mensal da Signing Key.
- Introduzir Signed TUF Metadata.

---

### 4.3 Huginn

#### 4.3.1 Ameaças

- Injeção em payloads ISO8583.
- Uso direto do banco (bypass do Sidecar).
- Conector malicioso.

#### 4.3.2 Controles

- Sanitização ISO8583.
- gRPC estrito.
- Bulkheads para conectores.

#### 4.3.3 Recomendações

- IDS para tráfego ISO8583.
- Observabilidade profunda nos conectores.

### 4.4 Yggdrasil Sidecar

#### 4.4.1 Ameaças

- Manipulação do SiP.
- Ataque ao roteador inteligente.
- Interceptação do tráfego local (escape do pod).

#### 4.4.2 Controles

- ServiceAccount required para gRPC.
- Projeção em memória assinada.
- SiP criptografado.

#### 4.4.3 Recomendações

- eBPF tracing para detecção de anomalias.
- gRPC firewall (envoy/opa-policy).

### 4.5 Svalinn (PKI)

#### 4.5.1 Ameaças

- Comprometimento da CA intermediária.
- Vazamento de shares do Shamir.
- Abuso das APIs /sign e /rotate.

#### 4.5.2 Controles

- Root offline.
- Assinatura via HSM/Vault.
- RBAC estrito.

#### 4.5.3 Recomendações

- Rotation automática de intermediates.
- Auditoria assinada de todas as ações.

---

### 4.6 Brokkr

#### 4.6.1 Ameaças

- CRD Injection.
- Provisionamento indevido.
- Ataque contra o Operator SDK.

#### 4.6.2 Controles

- RBAC.
- GitOps.
- Namespaces dedicados.

#### 4.6.3 Recomendações

- Webhook de validação OPA.
- Restrição por tenant no CRD.

---

### 4.7 Sindri

#### 4.7.1 Ameaças

- Criação maliciosa de Infrastructure Stamps.
- Alteração de topologia global.
- Vazamento de credenciais cloud.

#### 4.7.2 Controles

- MFA obrigatória.
- Ingressos assinados para mudanças.
- Least Privilege.

#### 4.7.3 Recomendações

- Workflows multi‑pessoa (Maker/Checker).
- Isolamento físico para API de Provisionamento.

---

## 5. Attack Trees

---

### 5.1 Fraudulent Payment Authorization

```
                    [Objetivo: Aprovar Pagamento Fraudulento]
                                    |
                 ------------------------------------------------
                 |                                              |
      [Comprometer SDK]                               [Comprometer Infra Cell]
        |         |          \                           |               Root      Hooking     MITM                    Sidecar RCE   Alterar Topologia
```

---

### 5.2 Break PKI Chain

```
            [Objetivo: Quebrar Cadeia de Confiança da Svalinn]
                               |
  ------------------------------------------------------------------
  |                        |                        |
Roubo Leaf Cert     Clonar Intermediate       Poisoning do Heimdall
```

---

### 6. Avaliação PCI-DSS (Resumo)

#### 6.1 Riscos PCI Relevantes

- PAN nunca aparece em nenhum backend (E2EE).
- pan_token é opaco → não é PCI-scope.
- A única superfície sensível é **Svalinn**.

#### 6.2 Exigências Relevantes

- Defesa contra tampering.
- Hardening de endpoints.
- Monitoramento de integridade.
- Gestão de chaves.

---

### 7. Controles Recomendados (Prioridade)

#### 7.1 Alta prioridade

- Certificate Pinning forte no Muninn.
- Rotação curta dos certificados leaf.
- OPA para Brokkr/Sindri.
- Monitoramento eBPF no Sidecar/Huginn.

#### 7.2 Média prioridade

- DLP em logs.
- WORM logging.
- Hash encadeado no Journal.

#### 7.3 Baixa prioridade

- IDS ISO8583.
- TUF para Heimdall.

---

### 8. Conclusão

A plataforma **Bifrost** apresenta maturidade superior à maioria das
arquiteturas de pagamento atuais, com:

- Zero Trust real,
- PKI própria,
- mTLS end-to-end,
- Banco distribuído com isolamento multi‑stamp,
- Event Sourcing imutável.

Com as recomendações deste documento, o risco residual cai para níveis
equivalentes às redes adquirentes e bandeiras internacionais.

---

## 2. Threat Matrix

---

# Bifrost Threat Matrix

Generated: 2025-11-25

| Ameaça | Probabilidade | Impacto | Severidade (PxI) | Mitigações |
|--------|--------------|---------|------------------|-------------|
| Spoofing do SDK | Média | Alta | Alta | Pinning, Secure Enclave, Cert TTL curto |
| Compromisso da PKI | Baixa | Crítico | Alta | Root offline, rotation, HSM |
| DDoS no Huginn | Alta | Alta | Crítico | Rate limiting, WAF, Shield |
| Manipulação do Journal | Baixa | Alta | Média | Hashing, append-only, Merkle |
| Invasão do Sidecar | Baixa | Crítico | Alta | Seccomp, RBAC restrito, OPA |
| Envenenamento de Topologia | Média | Alta | Alta | Assinatura ECDSA, CDN redundante |
| CRD Injection | Média | Alta | Alta | Gatekeeper, RBAC mínimo |

---

## 3. MITRE ATT&CK Mapping

---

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

---

## 4. Risk Register

---

# Bifrost Risk Register – PCI-DSS / ISO 27001

Generated: 2025-11-25

| ID | Risco | Descrição | Probabilidade | Impacto | Classificação | Controles Existentes | Controles Recomendados |
|----|--------|-----------|---------------|---------|----------------|-----------------------|------------------------|
| R-01 | PKI Compromise | Ataque à CA intermediária | Baixa | Crítico | Alto | Root offline, Vault | Rotation curta, HSM dedicado |
| R-02 | SDK Tampering | App modificado ou clonado | Média | Alta | Alta | Secure Enclave | Obfuscation, anti-debug |
| R-03 | MITM Heimdall | Topologia adulterada | Média | Alta | Alta | Assinatura ECDSA | TUF, key rotation mensal |
| R-04 | Sidecar RCE | Execução remota | Baixa | Crítico | Alto | RBAC, não-root | Seccomp, AppArmor |
| R-05 | DB Corruption | Falha/ataque ao YB | Baixa | Alta | Média | Multi-stamp | CDC monitoring |
| R-06 | CRD Injection | Alteração maliciosa | Média | Alta | Alta | GitOps | OPA Gatekeeper |
| R-07 | DDoS Gateway | Saturação Huginn | Alta | Alta | Crítico | CLSB | WAF, throttling |

---

## 5. Security Checklist

---

# Bifrost Security Checklist – Technical Hardening

Generated: 2025-11-25

## 1. Zero Trust

- [ ] mTLS obrigatório end-to-end
- [ ] Certificados leaf com TTL < 48h
- [ ] Pinning no Muninn
- [ ] Mutual auth Huginn ↔ Sidecar

## 2. PKI / Svalinn

- [ ] Root CA offline
- [ ] Rotation automática de intermediates
- [ ] Logging WORM
- [ ] Auditoria assinada do Vault

## 3. Huginn

- [ ] Harden gRPC schemas
- [ ] Bulkhead para conectores
- [ ] Rate limiting por Merchant

## 4. Sidecar (Yggdrasil)

- [ ] Seccomp / AppArmor
- [ ] PVC criptografado
- [ ] Hashing Merkle no Journal
- [ ] Monitoramento eBPF

## 5. Infraestrutura (Brokkr/Sindri)

- [ ] RBAC mínimo
- [ ] OPA Gatekeeper ativo
- [ ] Multi-party approval (Stamp creation)

## 6. Heimdall

- [ ] Key rotation mensal
- [ ] CDN redundante
- [ ] Hash + assinatura dupla no manifest

---

**Fim do documento consolidado.**
