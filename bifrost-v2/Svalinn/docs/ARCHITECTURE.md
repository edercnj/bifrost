# Svalinn — Architecture Overview

> **Versão:** 3.1.0 (Bifrost v2 Consolidation)
> **Última atualização:** Fevereiro 2026
> **Origem:** Migração de Svalinn v1 (ARCHITECTURE-OVERVIEW.md + 6 component docs + K8s injection spec)
> **Referência global:** Bifrost Platform Architecture

## 1. Sumário Executivo

O **Svalinn** é o pilar de segurança **Zero Trust** do Bifrost. Ele atua como:

1. **Global PKI Authority** — Emite identidades criptográficas fortes (X.509) para dispositivos (Muninn SDK) e serviços internos (SPIFFE/mTLS).
2. **Consensus Authority (PoA)** — Valida e autoriza identidades de Validators que podem selar blocos no Ledger Global.
3. **Policy Engine** — Armazena e distribui políticas de autorização via OPA (Open Policy Agent).

Em vez de "fazer login", cada dispositivo e microsserviço possui uma identidade criptográfica duradoura emitida pelo Svalinn, eliminando a necessidade de tokens de sessão efêmeros (JWT/OAuth2) no fluxo transacional crítico. A autenticação ocorre matematicamente na camada de rede (Handshake TCP/TLS), garantindo que, mesmo se o Banco de Identidade cair, as transações continuem fluindo com base em certificados válidos não expirados.

## 2. Componentes e Deploy

### 2.1 Componentes Principais

| Componente | Tipo | Papel | Escopo | Tecnologia |
|-----------|------|------|--------|-----------|
| **Svalinn Core** | Serviço | The Gatekeeper. Authority de Certificação + Policy Engine | Global (Singleton, Stamp-MGMT) | Java 21, Quarkus 3.x, Bouncy Castle |
| **Svalinn API** | Serviço | Gateway de entrada para CSRs (Certificate Signing Requests) | Global | Java 21, gRPC, Protobuf |
| **Svalinn Issuer** | K8s Controller | Workload Identity. Ponte entre Cert-Manager e Svalinn Core | Regional (Cada Stamp) | Java 21, Quarkus 3.x, K8s Controller |
| **Svalinn CRL Distributor** | Worker | The Town Crier. Compila e distribui listas de revogação (CRL) | Global (Worker, Stamp-MGMT) | Java 21, Quarkus 3.x, MinIO, Vault |
| **Svalinn OPA Sidecar** | Sidecar | Policy Decision Point (PDP) local. Executa política Rego | Regional (Injetado em Huginn Pods) | OPA v0.68+, Rego |
| **HashiCorp Vault** | Infra | Motor de assinatura PKI. Armazena chaves privadas de CA | Global (Singleton, Stamp-MGMT) | Vault 1.15.4+, Shamir's Secret Sharing |

### 2.2 Stack Tecnológico

| Domínio | Componente | Tecnologia | Justificativa |
|---------|-----------|-----------|--------------|
| **Core PKI** | PKI Engine | HashiCorp Vault 1.15+ | Engine de segredos open-source. Protege chaves privadas intermediárias. |
| **Segurança Mestra** | Unseal Mechanism | Shamir's Secret Sharing (3 de 5) | Reconstrução da chave mestra sem HSM proprietário. |
| **Proteção Raiz** | Root Key Storage | Vault (AES-256-GCM) | Root CA vive em Vault, acessível apenas após Unseal. |
| **Intermediate CA** | Service Layer | Java 21 / Quarkus 3.x | Valida regras antes de solicitar assinatura. |
| **Revogação** | Distribuidor de CRL | Java 21 / Quarkus 3.x + MinIO | Gera periodicamente CRL e publica em MinIO Global. |
| **Workload ID** | K8s Integration | cert-manager 1.12.6 + Svalinn Issuer | Automação de certificados para Pods internos. |
| **Storage** | Auditoria | YugabyteDB 2.20.2 (LTS) | Logs de emissão com replicação multi-regional. |
| **Automação** | Renovação de Certs | ACME v2 / SCEP RFC8894 | Sem intervenção humana. |
| **Identidade Humana** | Auth Provider | Keycloak v22+ | Validação de códigos de ativação para onboarding. |

### 2.3 Especificações Criptográficas

| Parâmetro | Especificação | Justificativa |
|-----------|--------------|--------------|
| Device Keys | ECDSA P-256 | Equilíbrio segurança/performance em dispositivos móveis/IoT. |
| CA Keys | ECDSA P-384 | Maior segurança para autoridade emissora. |
| Shamir Threshold | 3 de 5 | Comitê de 3 operadores necessário para Unseal. |
| Root CA TTL | 20 Anos | Evita cerimônias frequentes de rotação (Air-gapped). |
| Intermediate CA TTL | 5 Anos | Rotação planejada a cada 2-3 anos. |
| Device Cert TTL | Dinâmico (Policy) | Configurável (ex: 90 dias, 24h). |
| Rotation Window | Percentage Based | Acionada em % do TTL (ex: 75%). |

## 3. Fluxos Dinâmicos

### 3.1 Onboarding (Ativação de Dispositivo)

O dispositivo gera sua chave privada em hardware seguro (Secure Enclave), cria um CSR, e o envia ao Svalinn com um Activation Code temporário gerado pelo Keycloak.

```
1. [SDK Muninn] Gera chave privada em Secure Enclave + CreateCSR()
2. [SDK Muninn] → [Svalinn API] POST /sign {CSR, ActivationCode}
3. [Svalinn API] → [Keycloak] ValidateCode(ActivationCode)
4. [Svalinn API] → [Vanir] GetMerchantStatus(M-123)
5. [Svalinn API] → [Vault] Write PKI/Sign(CSR, TTL=Configured)
6. [Vault] → [Svalinn API] Certificado X.509 assinado
7. [Svalinn API] → [SDK Muninn] Retorna Certificado + Chain
8. [SDK Muninn] Armazena em Keychain/Secure Storage
```

**Pré-requisito:** Merchant criado no Vanir e ActivationCode gerado pelo Keycloak.

### 3.2 Rotação de CA Intermediária (Planned Rotation)

Processo automatizado de renovação sem downtime. A nova CA é publicada no Discovery, permitindo sobreposição de períodos de confiança.

```
1. [Scheduler] → [Svalinn Core] TriggerRotation(Type=Intermediate)
2. [Svalinn Core] → [Vault] GenerateKey(ECDSA P-384)
3. [Svalinn Core] → [Vault] SignIntermediate(CSR)
4. [Svalinn Core] Publica nova CA para Discovery
5. [Sidecars] Detectam mudança e atualizam TrustBundle
   (Confiam tanto na CA antiga quanto na nova por um período)
```

### 3.3 Validação Descentralizada (Zero Trust Transacional)

Mensagens chegam via TCP/TLS. O Ingress termina mTLS, extrai identidade do certificado, e passa para o Huginn. O OPA Sidecar valida autorização localmente sem chamar Svalinn.

```
1. [Muninn SDK] → [Ingress] ClientHello + Certificate
2. [Ingress] Valida Certificate contra Root CA (cached)
3. [Ingress] Extrai merchant_id do certificado
4. [Ingress] → [Huginn] Forward Request {X-Merchant-ID}
5. [Huginn] → [OPA Sidecar] CheckPermission(merchant_id, method, path)
6. [OPA Sidecar] Valida contra Bundle (cached locally)
7. [OPA Sidecar] → [Huginn] {allow: true/false, reason}
8. [Huginn] Processa ou nega transação
```

### 3.4 Revogação em Massa (Event-Driven)

Quando um Merchant é suspenso no Vanir, um evento é publicado via RabbitMQ. O Svalinn Core consome o evento, marca todos os certificados do merchant como revogados no Vault, e o CRL Distributor publica a CRL atualizada.

```
1. [Vanir] merchant.suspended event → RabbitMQ
2. [Svalinn Core] Consome evento
3. [Svalinn Core] → [Vault] SELECT revoked certs WHERE merchant_id=?
4. [Svalinn Core] Marca todos como REVOKED na DB
5. [CRL Distributor] Cron (a cada 15 min) → Compila nova CRL
6. [CRL Distributor] → [Vault] Sign CRL
7. [CRL Distributor] → [MinIO Global] PutObject(crl.pem)
8. [Heimdall] Serve CRL atualizada
9. [Sidecars] Sincronizam CRL (passivamente ou via polling)
```

## 4. Topologia de Infraestrutura

### 4.1 Matriz Global vs Regional

| Componente | Escopo | Local (Stamp) | Papel |
|-----------|--------|--------------|------|
| **Svalinn Core** | Global (Singleton) | Stamp-MGMT | Authority central. Único escritor no Vault. |
| **HashiCorp Vault** | Global (Singleton) | Stamp-MGMT | Engine criptográfico. Cofre das chaves de CA. |
| **Yggdrasil Sidecar** | Global (Instance) | Stamp-MGMT | Proxy de persistência para Audit Logs. |
| **RabbitMQ Bus** | Global (Singleton) | Stamp-MGMT | Barramento de eventos para revogação assíncrona. |
| **Svalinn Issuer** | Regional (Distribuído) | Cada Stamp | Agente local. Ponte K8s → Svalinn Global. |
| **Svalinn CRL Distributor** | Global (Worker) | Stamp-MGMT | Gera CRLs. Upload para MinIO. |
| **OPA Sidecar** | Regional (Per-Pod) | Huginn Pods | Decision Point local (sub-milissegundo). |
| **MinIO Global** | Global (Storage) | Stamp-MGMT | Object Storage para CRLs públicas, Roots, Artefatos. |
| **Heimdall CDN** | Global / Edge | Global CDN | Cache e distribuição de CRLs para internet. |

**Nota:** Stamps Regionais NÃO possuem chaves privadas de CA. Dependem inteiramente do Svalinn Issuer para solicitar identidades via mTLS.

## 5. Resiliência e Continuidade

### 5.1 Failover do Vault

| Cenário | Comportamento | RTO |
|---------|---------------|-----|
| Pod Vault Restart | K8s reschedule. Raft quorum mantido. | < 30s |
| Node Failure | Raft elege novo leader. Estado preservado. | < 60s |
| Full Vault Cluster Down | Operação degrada para "offline mode" via cache. | N/A (degrade) |
| Unseal Required | 3 de 5 operadores disponibilizam shares. | < 15min |

### 5.2 Validação Descentralizada em Modo Degradado

1. **Sidecars continuam validando** — Usam CRLs cacheadas localmente.
2. **Novas conexões aceitas** — Certificados válidos não expirados funcionam.
3. **Emissão pausada** — SDK retenta até Svalinn voltar.

### 5.3 Unseal Ceremony (Procedimento Crítico)

Requer coordenação entre 3 de 5 operadores autorizados para reconstruir a chave mestra do Vault.

```bash
# Operador 1
vault operator unseal <share-1>

# Operador 2
vault operator unseal <share-2>

# Operador 3
vault operator unseal <share-3>

# Verificar
vault status  # Sealed: false
```

## 6. Interfaces e Contratos

### 6.1 gRPC — Certificate Authority Service

```protobuf
service AuthorityService {
  rpc SignCertificate(SignCertificateRequest) returns (SignCertificateResponse);
  rpc RevokeCertificate(RevokeCertificateRequest) returns (RevokeCertificateResponse);
}

message SignCertificateRequest {
  bytes csr = 1;                     // PKCS#10 CSR (PEM/DER)
  string role = 2;                   // "MERCHANT", "VALIDATOR", "WORKLOAD"
  map<string, string> metadata = 3;  // ActivationCode, CellID, etc.
}

message SignCertificateResponse {
  bytes certificate = 1;             // X.509 Certificate (PEM)
  bytes ca_chain = 2;                // Cadeia de confiança
  int64 expires_at = 3;              // Timestamp de expiração
}
```

### 6.2 K8s CertificateRequest Integration

Cert-Manager cria `CertificateRequest` resources. Svalinn Issuer observa, valida ServiceAccount Token, e encaminha CSR ao Core para assinatura.

**SPIFFE ID Construído:**
```
spiffe://bifrost.io/ns/{namespace}/sa/{service_account}
```

Exemplo: `spiffe://bifrost.io/ns/payments/sa/checkout-api`

### 6.3 OPA Policy Service (gRPC)

```protobuf
service PolicyService {
  rpc CheckPermission(CheckPermissionRequest) returns (CheckPermissionResponse);
}

message CheckPermissionRequest {
  string policy_path = 1;      // "bifrost.authz.payment"
  string method = 2;           // "POST" ou gRPC full method
  repeated string path = 3;    // ["v1", "payments"]
  string merchant_id = 4;
  string device_id = 5;
  double amount = 6;
  string source_spiffe_id = 7;
}

message CheckPermissionResponse {
  bool allow = 1;
  string reason = 2;
  string policy_version = 3;
}
```

## 7. Dependências

| Componente | Criticidade | Impacto da Falha | Mitigação |
|-----------|-------------|-----------------|-----------|
| HashiCorp Vault | **CRÍTICA** | Incapacidade total de assinar certificados. | Unseal Manual. Failover ativo-ativo. |
| Svalinn Core | **CRÍTICA** | Falha em emissão/rotação de certs. | Failover. Instância secundária. |
| Vanir | **ALTA** | Falha em validação de Merchant. | Retry com backoff. Cache. |
| YugabyteDB | **MÉDIA** | Perda de logs de auditoria. | Queue em disco até DB voltar. |
| Heimdall CDN | **MÉDIA** | CRLs desatualizadas na borda. | Cache. Sidecars usam última CRL conhecida. |

## 8. OPA Sidecar Injection

O **Svalinn Mutation Webhook** intercepta criação de Pods no cluster. Se o Pod possui label `bifrost.io/inject-svalinn-opa: "true"`, o webhook injeta automaticamente:

1. Container OPA (porta 50051, gRPC)
2. ConfigMap com policy bundle
3. EmptyDir para cache de bundle

**Survival Mode:** Se OPA falhar, pode iniciar offline usando bundle cacheado anteriormente, garantindo continuidade de negócio.

## 9. Governança e Operação

### 9.1 Matriz de Autenticação

| Persona | Método | Provedor | Contexto |
|---------|--------|----------|----------|
| Dispositivo | mTLS + Payload Sign | Svalinn | Transações financeiras. |
| Serviço | mTLS (SPIFFE) | Svalinn | Comunicação E-W interna. |
| Humano | OIDC | Keycloak | Portal e Backoffice. |

### 9.2 Política de Retenção de Auditoria

| Tipo | Storage | Retenção | Justificativa |
|------|---------|----------|--------------|
| Audit Logs (Hot) | YugabyteDB | 90 Dias | Consulta imediata. Incidentes recentes. |
| Audit Logs (Cold) | MinIO Global | 5 Anos | Compliance PCI-DSS / Bacen. |

## 10. Registros de Decisão Arquitetural (ADRs Resumidos)

| ID | Título | Decisão | Impacto |
|----|--------|---------|--------|
| ADR-SEC-001 | Svalinn como PKI Global | Autoridade central de identidade Zero Trust. | Centraliza emissão de identidades fortes. |
| ADR-SEC-002 | Vault + Shamir | Uso de Vault e SSS para proteção de chaves. | Segurança sem HSM proprietário. |
| ADR-SEC-003 | Offline Root CA | Hierarquia com Root CA desconectada. | Protege raiz contra comprometimento online. |
| ADR-SEC-004 | Validação Descentralizada | Sidecars validam certs localmente (sub-ms). | Baixa latência. Resiliência. |
| ADR-SEC-005 | Onboarding via CSR | Geração de chaves em Secure Enclave. | Chave privada nunca sai do hardware. |
| ADR-SEC-006 | Renovação Automática | Rotação iniciada pelo SDK. | Continuidade sem intervenção manual. |
| ADR-SEC-007 | Fluxo Zero Trust | mTLS + assinatura de payload. | Elimina tokens de sessão. |
| ADR-SEC-008 | Governança e Revogação | Auditoria multi-regional. CRL distribuída. | Bloqueio rápido de dispositivos comprometidos. |
| ADR-SEC-009 | API gRPC | Contrato via gRPC/Protobuf. | Interfaces estritas e eficientes. |

## 11. Métricas e SLOs

### 11.1 Métricas Principais

| Métrica | Tipo | Descrição | Threshold |
|---------|------|-----------|-----------|
| `svalinn_certs_issued_total` | Counter | Total de certs emitidos. | — |
| `svalinn_certs_revoked_total` | Counter | Total de certs revogados. | — |
| `svalinn_cert_sign_latency_ms` | Histogram | Latência de assinatura. | P99 < 500ms |
| `svalinn_crl_size_bytes` | Gauge | Tamanho da CRL. | > 10MB ⚠️ |
| `svalinn_vault_seal_status` | Gauge | 0 = unsealed, 1 = sealed. | = 1 🚨 |
| `svalinn_active_certs` | Gauge | Certs ativos não expirados. | — |
| `svalinn_cert_expiry_days` | Gauge | Dias até expiração. | < 7 dias ⚠️ |

### 11.2 SLIs/SLOs

| Categoria | SLI | SLO | Janela |
|-----------|-----|-----|--------|
| **Disponibilidade** | Taxa de sucesso em sign | 99.95% | 30 dias |
| **Latência** | P99 de assinatura | < 500ms | 5 min |
| **Freshness** | Idade da CRL distribuída | < 1h | 1h |
| **Segurança** | Taxa de validações bem-sucedidas | > 99.9% | 24h |

### 11.3 Alertas Críticos

| Alerta | Severidade | Condição | Ação |
|--------|-----------|----------|------|
| `SvalinnVaultSealed` | **P1** | > 5 min | Iniciar Unseal |
| `SvalinnCertSignLatencyHigh` | **P2** | P99 > 2s por 10 min | Escalar Vault |
| `SvalinnCRLStale` | **P2** | Não atualizada > 2h | Verificar Distributor |
| `SvalinnCertExpiringCA` | **P1** | < 30 dias | Iniciar rotação |
| `SvalinnBulkRevocationFailed` | **P2** | Falha em massa | Retry / investigar |

---

**Última atualização:** Fevereiro 2026
**Próximas etapas:** Implementação de rotação de Root CA (Break-Glass). Integração com SPIRE em produção.
