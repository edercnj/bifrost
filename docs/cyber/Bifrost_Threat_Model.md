---
id: bifrost-threat-model
title: Bifrost Threat Model – Full Security Analysis
version: 1.0.0
generated_at: 2025-11-25
status: Complete
---

# 🛡️ Bifrost Threat Model – Modelagem Completa de Ameaças

**Especialista:** Cyber Security / Pagamentos  
**Escopo:** Muninn, Huginn, Yggdrasil, Heimdall, Brokkr, Sindri, Svalinn, Infraestrutura e Fluxos de Pagamento

---

## 1. Visão Geral da Arquitetura

A plataforma **Bifrost** é composta por um ecossistema de serviços altamente distribuídos, alinhado a Zero Trust, mTLS universal, event sourcing, PKI própria, multi‑cloud e multi‑tenant.

Componentes avaliados:

- **Muninn** – SDK / app do merchant, opera na borda.  
- **Huginn** – Orquestrador stateless de pagamentos.  
- **Yggdrasil Sidecar** – Data plane crítico: caching, routing, journal e SiP.  
- **Heimdall** – Distribuição segura de topologia via CDN.  
- **Svalinn** – PKI global (Root Offline + CA intermediária).  
- **Brokkr** – Operator que cria infraestrutura das UBCs.  
- **Sindri** – Provisionamento global de Stamps multi‑cloud.  
- **YugabyteDB** – Banco distribuído multi‑região.  

Cada bloco analisa ameaças usando **STRIDE**, **OWASP**, **MITRE ATT&CK**, **PCI-DSS** e práticas de redes de pagamento.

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

- Event Sourcing com *append-only*.  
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
- Injeção no Brokkr que cria UBCs falsos.  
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
      [Comprometer SDK]                               [Comprometer Infra UBC]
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

A plataforma **Bifrost** apresenta maturidade superior à maioria das arquiteturas de pagamento atuais, com:

- Zero Trust real,  
- PKI própria,  
- mTLS end-to-end,  
- Banco distribuído com isolamento multi‑stamp,  
- Event Sourcing imutável.

Com as recomendações deste documento, o risco residual cai para níveis equivalentes às redes adquirentes e bandeiras internacionais.

---

Fim do documento.
