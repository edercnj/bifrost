# 🛡️ Bifrost — Golden Template Svalinn (v1.0)

**Tipo:** Security-Control-Plane-Spec (Golden Template)  
**Domínio:** Global Zero-Trust Identity & PKI Plane  
**Responsável:** Bifrost Security Team  
**Status:** Draft (Baseado em Svalinn v2.2.0 — Audit-Remediation)

---

## 0. Propósito deste Golden Template

Este documento define o **padrão canônico de arquitetura do Svalinn**, a Autoridade Certificadora (CA) Global e Provedor de Identidade Criptográfica do Bifrost.

Ele serve como:

- Referência para implementações, revisões de segurança e auditorias;  
- Fonte de verdade para componentes que dependem de mTLS e identidade forte;  
- Base para IaC (Terraform), Kubernetes (Helm) e observabilidade;  
- Guia para rotação, revogação, governança e distribuição de CRLs.

---

## 1. Sumário Executivo

O **Svalinn** é a fundação de segurança do Bifrost, implementando:

- Identidade criptográfica forte para Muninn e workloads;  
- mTLS obrigatório entre serviços;  
- Assinatura de payloads no caminho crítico;  
- Validação descentralizada pelas aplicações e sidecars;  
- Modelo Zero-Trust completo para o ecossistema.

### 1.1 Visão de alto nível

No MVP, o Svalinn é composto por:

- `svalinn-api`  
- `svalinn-crl-distributor`  
- PKI Engine (HashiCorp Vault)  
- cert-manager (Workload Identity)  
- Banco de auditoria

Em evolução futura:

- OCSP distribuído  
- Políticas dinâmicas de revogação  
- Suporte completo a SPIFFE/SPIRE  
- Intermediárias regionais automatizadas

---

## 2. Glossário Ubíquo (Mini Versão)

| Termo | Definição |
|-------|-----------|
| **Svalinn** | Autoridade Certificadora Global. |
| **mTLS** | Autenticação mútua com X.509. |
| **CSR** | Pedido de assinatura de certificado. |
| **Shamir** | Algoritmo para dividir a key-mestre. |
| **Device Cert** | Certificado local emitido para Muninn. |
| **Workload Cert** | Certificado para Pods via cert-manager. |
| **CRL** | Lista de certificados revogados. |
| **SPIFFE ID** | Identidade padronizada para workloads. |

---

## 3. Papel do Svalinn no Ecossistema

### 3.1 Bounded Context

Domínio: **Security-Core / Global Identity Plane**

Responsabilidades:

- Emitir certificados para devices e workloads;  
- Validar identidade via Keycloak e Vanir;  
- Assinar CRLs e distribuir globalmente;  
- Permitir autenticação mútua em todos os serviços;  
- Suprir material criptográfico para canais críticos.

### 3.2 Interações principais

- Muninn SDK → onboarding, rotação, assinatura  
- Sidecars → validação local de certificados  
- Huginn → validação de payloads e certificados  
- Vanir → valida Merchant/Device  
- Keycloak → valida Activation Code  
- Vault → assina certificados  
- Heimdall → distribui CRLs

---

## 4. Drivers Arquiteturais

1. Zero Trust total  
2. Offline Root CA  
3. Validação descentralizada  
4. Rotação automática  
5. Padrões avançados de PKI  
6. Auditoria multi-regional  
7. Performance no caminho crítico

---

## 5. Arquitetura Lógica

### 5.1 Componentes

| Componente | Tipo | Tecnologia | Papel |
|-----------|------|-----------|-------|
| `svalinn-api` | Service | Go | Assina CSRs e controla emissão/rotação |
| `svalinn-crl-distributor` | Worker | Go | Gera e publica CRLs |
| `vault-pki-engine` | PKI Engine | Vault | Assina certificados |
| `cert-manager` | Operator | K8s | Emite certificados de workload |
| `svalinn-audit-db` | Database | YBDB | Auditoria e trilha de segurança |

### 5.2 Container Model

- `svalinn-api` — Stateless  
- `svalinn-crl-distributor` — Worker/Job  
- Vault — Stateful  
- Root CA — Air-Gapped  
- cert-manager — Control-loop contínuo

---

## 6. Topologia Multi-Stamps

Svalinn é **global**, replicado de forma lógica:

- Root CA única  
- Intermediate CA (Vault) global  
- CRLs distribuídas para todos os Stamps  
- Sidecars validam certificados localmente  
- Validação sem latência cross-region

---

## 7. Fluxos Essenciais

### 7.1 Onboarding (Muninn)

1. Merchant criado no Vanir  
2. Activation Code gerado via Portal  
3. SDK gera chave  
4. CSR → Svalinn  
5. Validação Keycloak/Vanir  
6. Vault assina CSR  
7. Certificado entregue ao SDK

### 7.2 Rotação

- SDK roda timer (<30 dias)  
- Novo par de chaves  
- Autenticação via mTLS  
- `/rotate`  
- Substituição do antigo

### 7.3 Revogação

1. Portal → revoke  
2. Svalinn adiciona serial à CRL  
3. Publicação global  
4. Sidecar rejeita conexões daquele certificado

### 7.4 Caminho Zero-Trust

- Payload assinado pelo SDK  
- mTLS com certificado do Svalinn  
- Validação local pelo Sidecar  
- Huginn valida assinatura

---

## 8. Padrões de Deployment

### 8.1 Terraform

Módulos:

- `bifrost-service`  
- `vault-pki`  
- `yugabyte`  
- `observability`  
- `cert-manager`

Tags obrigatórias:

- `Project=Bifrost`  
- `BoundedContext=Security-Plane`  
- `Service=Svalinn`

### 8.2 Kubernetes / Helm

- Deployment seguro, PSA restricted  
- ExternalSecrets  
- cert-manager + CRDs  
- ServiceMonitor  
- CronJob do CRL Distributor

---

## 9. Observabilidade

### 9.1 Métricas

- `svalinn_certificates_issued_total`  
- `svalinn_signing_latency_seconds`  
- `svalinn_crl_size`  
- `svalinn_rotation_requests_total`

### 9.2 Logs

Campos:

- `component=svalinn`  
- `event=sign|rotate|revoke|crl_publish`  
- `serial`  
- `trace_id`

### 9.3 Tracing

- OTel habilitado  
- Span por operação  
- Atributos: identidade, tipo (device/workload)

---

## 10. Contratos

### 10.1 CA Service (gRPC)

- `SignIdentity`  
- `RotateIdentity`  
- `RevokeCertificate`

### 10.2 CRL Endpoint

- GET `/crl.pem`  
- TTL recomendado: 15 minutos

---

## 11. Matriz de Dependências

| De | Para | Tipo | Observação |
|----|------|------|------------|
| Svalinn | Vault | Crítico | Assinatura |
| Svalinn | Keycloak | Alto | Onboarding |
| Svalinn | Vanir | Alto | Merchant válido |
| Svalinn | YBDB | Médio | Auditoria |
| Svalinn | Heimdall | Médio | CRL global |

---

## 12. ADRs Relevantes

- ADR-SVALINN-01 — Global PKI  
- ADR-SVALINN-02 — Shamir & Vault  
- ADR-SVALINN-03 — Offline Root CA  
- ADR-SVALINN-04 — Validadores descentralizados  
- ADR-SVALINN-05 — CSR Onboarding  
- ADR-SVALINN-06 — Rotação Automática  
- ADR-SVALINN-07 — Payload Signing  
- ADR-SVALINN-08 — Policies de Revogação  
- ADR-SVALINN-09 — API Oficial do Svalinn

---

## 13. Uso do Template

Usado para:

- Documentar novas versões do Svalinn  
- Criar ambientes Bifrost  
- Configurar PKI global  
- Criar automações de segurança  
- Definir governança de certificados  
- Criar prompts de IA alinhados ao Control Plane  
- Manter consistência com Vanir, Sindri, Yggdrasil e Heimdall

