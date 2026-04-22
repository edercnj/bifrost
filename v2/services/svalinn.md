---
service: svalinn
version: v7.0
runtime: Java 21 / Quarkus 3.x
location: Stamp-MGMT
domain: Control Plane
---

# Svalinn — PKI & Identity Authority

---

## 1. Visão Geral

### Objetivo

Svalinn é a autoridade certificadora (CA) global da plataforma e o pilar de segurança Zero Trust do Bifrost. Emite certificados X.509 para dispositivos e workloads, gerencia mTLS, publica CRLs, assina artefatos de confiança (mapas de topologia do Heimdall e routing rules do Huginn) e emite Validator IDs para autorização de escrita em logs de auditoria. Elimina tokens de sessão (JWT/OAuth2) no fluxo transacional, substituindo logins efêmeros por identidades criptográficas fortes.

> **Nota Mitológica:** Na mitologia nórdica, Svalinn ("O Resfriador") é o escudo lendário que se posta diante do Sol para impedir que as montanhas e o mar queimem com seu calor. Analogamente, este componente é o escudo criptográfico que protege a plataforma Bifrost, interceptando e validando cada conexão antes que ela possa tocar o núcleo do sistema.

### Responsabilidades

- Emissão de certificados X.509 para dispositivos ([Muninn](muninn.md)) via fluxo CSR + ActivationCode assinado pelo [Vanir](vanir.md) (Ed25519).
- Emissão de Validator IDs para Stamps com extensão OID `1.3.6.1.4.1.BIFROST.VALIDATOR` — usados para RBAC na escrita em logs de auditoria append-only.
- Assinatura de mapas de topologia do [Heimdall](heimdall.md) (ES256) — garante integridade dos mapas consumidos pelo [Muninn](muninn.md).
- Assinatura de regras de negócio JSON (ES256) consumidas pelo [Huginn](huginn.md) (Routing Rules Engine).
- Gerenciamento de mTLS via HashiCorp Vault (backend de PKI) e SPIFFE/SPIRE (workload identity).
- Publicação de Certificate Revocation Lists (CRL Base + CRL Delta) via Object Storage (S3-compatible) + [Heimdall](heimdall.md) (CDN).
- OCSP Responder embutido (RFC 6960) com OCSP Stapling nos ingress controllers.
- Emergency Revocation Push via Kafka Global para invalidação imediata (< 1 min) de certificados comprometidos.
- Artifact Revocation List (ARL) para revogação antecipada de mapas e routing rules assinados.
- Rotação automática de certificados — device, intermediate CA e root (break-glass).
- Bulk Revocation event-driven via Kafka Global (consome `MerchantSuspended` → revoga todos os certificados).
- Trust Anchor Discovery endpoint (`GET /api/v1/trust-anchors`) — publicação de chaves públicas ativas para rotação dinâmica no SDK.
- Rate Limiting por role/caller com circuit breaker no Vault para proteção contra abuso.
- Rule Policy Engine — validação de políticas de segurança antes de assinar routing rules (separation of duties).
- Audit logging em PostgreSQL Global (hot, 90 dias) com archival para Object Storage (cold, 5 anos).
- Publicação de eventos de segurança no Kafka Global (`bifrost.security.certs`, `bifrost.security.crl`, `bifrost.security.artifacts`).

### Stack Tecnológico

| Componente           | Tecnologia                          | Detalhes                                                                           |
| :------------------- | :---------------------------------- | :--------------------------------------------------------------------------------- |
| **Runtime**          | Java 21 / Quarkus 3.x              | Serviço REST stateless. Deployment como `svalinn-core` no Stamp-MGMT.              |
| **PKI Engine**       | HashiCorp Vault v1.15+              | Backend de PKI. Armazena CA intermediárias. Assina CSRs via engine interna. Root CA offline (air-gapped). |
| **Unseal (Prod)**    | Cloud KMS Auto-Unseal               | Auto-unseal via KMS do cloud provider (AWS KMS, GCP Cloud KMS, Azure Key Vault, OCI KMS). Shamir (3/5) mantido como break-glass. |
| **Unseal (Dev/CI)**  | SoftHSM (PKCS#11)                   | Implementação software PKCS#11. Mesma API que produção, sem proteção real.          |
| **Workload ID**      | SPIFFE/SPIRE 1.8.7                  | Workload Identity para mTLS entre pods. Integração via cert-manager.               |
| **cert-manager**     | cert-manager 1.12.6 (K8s Operator)  | Automação de emissão/rotação de certificados para pods internos.                   |
| **Identity**         | Keycloak v22+                       | Gestão de identidade humana (Portal, Backoffice, APIs admin). Não participa do fluxo de onboarding de devices. |
| **Banco**            | PostgreSQL Global (HA via streaming replication) | Audit log de operações de PKI. Compartilhado com Vanir no Stamp-MGMT. Retenção: 90 dias. |
| **Storage (Cold)**   | Object Storage (S3-compatible)      | Audit logs arquivados (5 anos). CRLs e Root Certs publicados. Provider encapsulado via Crossplane. |
| **Mensageria**       | Kafka Global (KRaft)                | Consome eventos de master data (`MerchantSuspended`). Publica eventos de segurança (`CertIssued`, `CertRevoked`). |
| **Kafka Fallback**   | Tabela `kafka_fallback` (PG Global) | Buffer local quando Kafka indisponível. Drainer automático reprocessa ao reconectar. |
| **Protocolo**        | ACME v2 / SCEP RFC8894              | Automação de renovação de certificados sem intervenção humana.                     |

### Padrões Arquiteturais

> Referência: [Padrões Globais](../02-padroes-globais.md)

- **Zero Trust:** toda comunicação autenticada. Nenhum serviço confia em outro sem certificado válido. Autenticação mútua (mTLS) obrigatória em todos os saltos de rede.
- **Identity as Perimeter:** para tráfego de rede (mTLS). Substitui tokens de sessão por identidades criptográficas na camada TCP/TLS.
- **Identity as Authorization:** Validator IDs (certificados com OID `BIFROST.VALIDATOR`) funcionam como RBAC criptográfico — apenas Stamps autorizados podem escrever em logs de auditoria append-only e participar de operações privilegiadas.
- **Offline Root CA:** chave raiz nunca toca a rede. Vive em cofre físico (air-gapped), usada apenas em cerimônias para assinar CAs Intermediárias.
- **Validação Descentralizada:** sidecars e ingress controllers validam certificados localmente via CRLs cacheadas, sem chamadas síncronas ao Svalinn. Garante baixa latência e resiliência.
- **Don't Roll Your Own Crypto:** componentes de mercado robustos (Vault, SPIFFE) para gestão de chaves e segredos.
- **Crypto Agility:** todos os artefatos assinados incluem `alg` e `kid`, permitindo rotação de algoritmos e chaves sem redeployar consumidores. Preparação para migração pós-quântica (ML-DSA-65).
- **Separation of Duties:** assinatura de routing rules precedida por validação de políticas (Rule Policy Engine) e exigência de approval trail (author + approvers).
- **Cloud KMS Multi-Cloud:** Vault auto-unseal via KMS nativo do cloud provider. Elimina cerimônia Shamir no dia-a-dia. Shamir preservado como break-glass.
- **Kafka publish + Fallback:** após escrita no PG Global, Svalinn publica eventos no Kafka Global. Se Kafka falhar, `kafka_fallback` no PG Global garante zero perda. Drainer automático reprocessa ao reconectar. Mesmo padrão mental do SiP no Huginn.

### Localização

**Stamp-MGMT** (Nível 2 — Control Plane Global). Singleton: único ponto de escrita no Vault. Stamps Regionais acessam via `Svalinn Issuer` (agente local) sobre mTLS.

---

## 2. Regras de Negócio

### 2.1 Hierarquia de Confiança (CA Chain)

A PKI opera com hierarquia de três níveis: Root CA (offline) → Intermediate CA (online, no Vault) → Device/Workload Certs.

```mermaid
graph TB
    Root["🔒 Root CA (Offline / Air-Gapped)<br/>ECDSA P-384 · TTL: 20 anos"]
    IntCA["🛡️ Intermediate CA (Vault)<br/>ECDSA P-384 · TTL: 5 anos"]
    DevCert["📱 Device Cert (Muninn)<br/>ECDSA P-256 · TTL: Dynamic"]
    WkCert["⚙️ Workload Cert (SPIFFE)<br/>ECDSA P-256 · TTL: 24h"]
    ValCert["🧭 Validator Cert (Stamp)<br/>Ed25519 · OID: BIFROST.VALIDATOR"]

    Root --> IntCA
    IntCA --> DevCert
    IntCA --> WkCert
    IntCA --> ValCert
```

### 2.2 Especificações Criptográficas

| Parâmetro               | Especificação        | Justificativa                                                                 |
| :---------------------- | :------------------- | :---------------------------------------------------------------------------- |
| **Device Keys**         | ECDSA P-256          | Equilíbrio entre segurança e performance em dispositivos móveis/IoT.          |
| **CA Keys**             | ECDSA P-384          | Maior segurança para a autoridade emissora, com menor overhead que RSA 4096.  |
| **Validator Keys**      | Ed25519              | Alta performance para assinatura em operações privilegiadas (RBAC cripto).    |
| **Map/Rules Signing**   | ES256 (ECDSA P-256)  | Assinatura de mapas Heimdall e routing rules Huginn. Verificável client-side. |
| **Shamir Threshold**    | 3 de 5 (break-glass) | Cloud KMS como seal primário (auto-unseal). Shamir preservado como fallback se KMS indisponível. |
| **Root CA TTL**         | 20 Anos              | Longa duração para evitar cerimônias frequentes de rotação de raiz.           |
| **Intermediate CA TTL** | 5 Anos               | Rotação planejada a cada 2-3 anos.                                            |
| **Device Cert TTL**     | Dynamic (Policy)     | Definido via configuração (ex: 90 dias, 24h). Ajuste de postura de segurança. |
| **Rotation Window**     | Percentage Based     | Rotação acionada em % do TTL (ex: 75%). Definido pelo Svalinn Core.           |
| **Crypto Agility**      | ML-DSA-65 (Dilithium) | Suporte futuro para algoritmos pós-quânticos. Roadmap 2027-2028. Alg/KID versionado. |

> **Governança de Tempo:** O Svalinn é a autoridade temporal. Datas de expiração solicitadas em CSRs são **ignoradas**. O Core impõe o TTL configurado na política.

### 2.3 Validator IDs (Identity-Based Authorization)

O Bifrost usa identidades criptográficas como mecanismo de RBAC para operações privilegiadas:

1. **Emissão de Validator ID:** Novo Stamp provisionado pelo [Sindri](sindri.md) → Sindri solicita identidade `Role=Validator` → Svalinn emite certificado X.509 com extensão OID `1.3.6.1.4.1.BIFROST.VALIDATOR` (Ed25519).
2. **RBAC Criptográfico:** Logs de auditoria append-only (PostgreSQL) rejeitam escrita se a conexão mTLS não apresentar certificado com flag `VALIDATOR`. Enforcement via RBAC no PostgreSQL (`validator_writer` role) + validação de certificado no ingress.
3. **Revogação de Validator:** Stamp comprometido → identidade revogada na CRL → Stamp perde permissão de escrita em logs de auditoria e operações privilegiadas. Próxima CRL propagada invalida o acesso.

> **Nota Histórica:** Nas versões 1.x–3.x, Validator IDs participavam de um consenso PoA com Global Ledger (immuDB). A partir da v4.0 (ADR-024), o ledger foi substituído por log append-only nativo em PostgreSQL, mas os Validator IDs foram preservados como mecanismo de RBAC criptográfico — mais simples e igualmente seguro.

### 2.4 Assinatura de Artefatos de Confiança

O Svalinn assina dois tipos de artefatos consumidos por outros serviços:

**Mapas de Topologia (Heimdall):**
- [Heimdall](heimdall.md) solicita assinatura ES256 dos mapas de topologia antes de publicá-los.
- [Muninn](muninn.md) (SDK) valida a assinatura usando chave pública do Svalinn embarcada no binário.
- Mapas com assinatura inválida são rejeitados pelo SDK.

**Routing Rules (Huginn):**
- Rules JSON usadas pelo [Huginn](huginn.md) são assinadas pelo Svalinn (ES256) antes da publicação.
- Huginn verifica assinatura antes de aplicar qualquer regra — regras com assinatura inválida são rejeitadas.
- Fluxo: Engineer push via CI/CD → Approval Gate (2-of-N reviewers) → Rule Policy Engine valida segurança (thresholds, concentração de roteamento, flags high_risk) → Svalinn assina hash (Vault) com audit trail (author_id, approvers) → publicado via Kafka → Huginn consome e verifica.
- Se Rule viola política → rejeitada com alerta P2. Campos `author_id` e `approvers` persistidos em audit log para rastreamento.

**Artifact Revocation List (ARL):**
- Análogo à CRL, mas para artefatos assinados (mapas de topologia, routing rules). Publicada no Object Storage.
- Emergency Override via Kafka: evento `ArtifactRevoked` no topic `bifrost.security.artifacts` permite revogação imediata (< 1 min) sem esperar publicação da ARL.
- Flag `supersedes=[version_list]` no artefato invalida implicitamente versões anteriores.
- Endpoint: `GET /api/v1/artifacts/status?type=X&version=Y` retorna `ACTIVE` ou `REVOKED` para verificação on-demand.

### 2.5 Matriz de Autenticação

| Persona         | Método              | Provedor | Contexto                                      |
| :-------------- | :------------------ | :------- | :-------------------------------------------- |
| **Dispositivo** | mTLS + Payload Sign | Svalinn  | Transações financeiras (Muninn → Huginn).     |
| **Serviço**     | mTLS (SPIFFE)       | Svalinn  | Comunicação interna East-West entre pods.     |
| **Validator**   | mTLS + RBAC Cripto  | Svalinn  | Escrita em logs de auditoria append-only.     |
| **Humano**      | OIDC                | Keycloak | Acesso ao Portal, Backoffice e APIs admin (apenas admin — não participa do onboarding de devices). |

---

## 3. Especificações de Plataforma

### 3.1 Componentes Internos

| Componente                  | Papel                                                                           | Escopo                     |
| :-------------------------- | :------------------------------------------------------------------------------ | :------------------------- |
| **Svalinn Core**            | **The Gatekeeper.** Interface de Emissão, Validação e Assinatura via REST.      | Global (Singleton)         |
| **Svalinn CRL Distributor** | **The Town Crier.** Gera CRLs e publica no Object Storage.                     | Global (Worker)            |
| **Svalinn Issuer**          | **Workload Identity.** Ponte K8s → Svalinn Global (cert-manager).              | Regional (Distribuído)     |
| **Svalinn OCSP Responder**  | **The Verifier.** OCSP Responder embutido (RFC 6960). Verifica status de certificados em tempo real. | Global (Singleton) |
| **Svalinn Rate Limiter**    | **The Bouncer.** Rate limiting por role/caller com circuit breaker no Vault.    | Global (Embedded)          |

### 3.2 Matriz de Topologia (Global vs Stamp)

| Componente              | Escopo de Execução         | Local (Stamp)                    | Papel na Arquitetura                                                      |
| :---------------------- | :------------------------- | :------------------------------- | :------------------------------------------------------------------------ |
| **Svalinn Core**        | Global (Singleton)         | Stamp-MGMT                       | Authority central. Único ponto de escrita no Vault.                       |
| **HashiCorp Vault**     | Global (Singleton)         | Stamp-MGMT                       | Engine criptográfico. Chaves privadas das CAs Intermediárias.             |
| **PostgreSQL Global**   | Global (HA)                | Stamp-MGMT                       | Audit log de operações de PKI. Compartilhado com Vanir.                   |
| **Kafka Global**        | Global (KRaft)             | Stamp-MGMT                       | Event bus para revogação, notificações e sincronização.                   |
| **Svalinn Issuer**      | Regional (Distribuído)     | Stamp-Payment, Stamp-Bank...     | Agente local. Ponte K8s → Svalinn Global via mTLS.                       |
| **Svalinn Distributor** | Global (Worker)            | Stamp-MGMT                       | Gera CRLs e upload para Object Storage.                                  |
| **Object Storage**      | Global (S3-compatible)     | Stamp-MGMT                       | Artefatos públicos (CRLs, Root Certs) + cold archive (audit logs).       |
| **Heimdall**            | Global / Edge              | Global CDN                       | Cache e distribuição de CRLs para a borda.                               |

> **Nota:** Stamps Regionais não possuem chaves privadas de CA. Dependem inteiramente do `Svalinn Issuer` para solicitar identidades ao Core Global via mTLS.

### 3.3 Resiliência e Continuidade

**Failover do Vault:**

| Cenário                     | Comportamento                                       | RTO           |
| :-------------------------- | :-------------------------------------------------- | :------------ |
| **Pod Vault Restart**       | Kubernetes reschedule. Raft quorum mantido.         | < 30 sec      |
| **Node Failure**            | Raft elege novo leader. Estado preservado.          | < 60 sec      |
| **Full Vault Cluster Down** | Operação degrada para "offline mode" via cache.     | N/A (degrade) |
| **Unseal Required**         | Cloud KMS auto-unseal automático. Shamir (3/5) apenas como break-glass se KMS indisponível. | < 30 sec (KMS) / < 15 min (Shamir break-glass) |

**Validação Descentralizada (Svalinn Core indisponível):**

1. Ingress controllers e sidecars continuam validando — usam CRLs cacheadas localmente.
2. Novas conexões aceitas — certificados válidos não expirados funcionam.
3. Emissão de novos certificados pausada — SDK retenta até Svalinn voltar.
4. Assinatura de mapas/rules pausada — Heimdall e Huginn operam com artefatos já assinados (respeitando TTL).

**Kafka indisponível:**

1. Eventos de segurança (`CertIssued`, `CertRevoked`) persistidos na tabela `kafka_fallback` (PG Global).
2. Drainer automático (`@Scheduled`) reprocessa quando Kafka retorna.
3. Bulk revocation de merchants pausada — fila de eventos acumula no Kafka (at-rest). Ao retornar, processamento retoma.

### 3.3.1 Vault Seal — Matriz Multi-Cloud

| Ambiente      | Vault Seal Type   | Provider              | FIPS Level | Custo/mês  |
| :------------ | :---------------- | :-------------------- | :--------- | :--------- |
| **Dev/CI**    | shamir (dev mode) | SoftHSM (PKCS#11)    | N/A        | $0         |
| **Staging**   | transit           | Vault primário        | N/A        | ~$50       |
| **Prod AWS**  | `awskms`          | AWS KMS (CMK)         | Level 3    | ~$1        |
| **Prod GCP**  | `gcpckms`         | GCP Cloud KMS         | Level 3    | ~$1        |
| **Prod Azure**| `azurekeyvault`   | Azure Key Vault (Premium) | Level 2* | ~$5    |
| **Prod OCI**  | `ocikms`          | OCI KMS (Virtual Private Vault) | Level 3 | ~$3  |
| **Prod Blue Ocean** | `transit` ou `pkcs11` | Transit Vault ou PKCS#11 HSM | Variável | Variável |

> \* Azure Key Vault Premium usa HSM-backed keys (Level 2). Para Level 3, Azure oferece Managed HSM (~$4,800/mês) — só justificável se regulatório exigir.

### 3.3.2 Hardening do Node do Vault

- **Container:** `securityContext.readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`
- **Seccomp:** Block `ptrace`, `process_vm_readv` (previne memory dump)
- **Pod Security Standard:** `restricted`
- **Node dedicado:** taint/toleration para isolar Vault em nodes dedicados
- **Audit:** `audit.k8s.io` + Falco para detecção de comportamento anômalo

### 3.3.3 Vault Disaster Recovery

**Vault Snapshot Automatizado:**
- `vault operator raft snapshot save` executado a cada 6h via CronJob.
- Armazenado em Object Storage (S3-compatible) com encryption at rest (KMS do cloud provider).
- Retenção: 30 snapshots (7.5 dias).

**Cross-Region Replication:**
- Réplica read-only do Vault em outra região (Vault Performance Replication, Enterprise).
- RPO < 6h, RTO < 1h.
- Promover réplica ao primário se necessário.

**Key Escrow da CA Intermediária:**
- Backup da chave privada da CA Intermediária (encrypted com chave derivada de Shamir shares) em cofre físico.
- Quórum de 3 operadores para recuperação.
- Testado anualmente.

**DR Drill Trimestral:**
- Teste de disaster recovery a cada 90 dias.
- Métrica: `svalinn_dr_drill_last_success_timestamp`.
- Alerta se > 120 dias sem drill bem-sucedido.

**DR Cross-Cloud Procedure:**
- Seal migration quando restaurando para cloud diferente.
- Restore snapshot em ambiente temporário com acesso a KMS-A.
- `vault operator seal -migrate` para KMS-B.
- Validar integridade da CA (emitir cert de teste, verificar chain).
- Promover como novo primário.

### 3.4 Distribuição de Confiança (Trust Anchor)

Para que o Muninn SDK confie no Svalinn na "primeira conversa" (Onboarding), ele precisa conhecer previamente a Chave Pública da Root CA.

**Multi-Key Trust Store no SDK:**
- SDK embarca Trust Store com N chaves públicas indexadas por `kid` (ex: `svalinn-sign-2026a`, `svalinn-sign-2026b`).
- Valida assinatura usando o `kid` indicado no artefato.
- Se `kid` não existir no Trust Store local, SDK tenta atualizar via endpoint seguro.

**Trust Anchor Discovery Endpoint:**
- `GET /api/v1/trust-anchors` retorna lista de chaves públicas ativas, assinadas pela Root CA.
- SDK faz pull periódico (24h) + on-demand quando `kid` desconhecido.
- Servido via CDN com cache de 1h para não gerar carga.

**Overlap Period obrigatório:**
- Toda rotação de chave de assinatura mantém chave antiga ativa por pelo menos 90 dias.
- Svalinn assina com nova chave; SDKs com Trust Store antigo validam pela chave anterior.
- `kid` permite coexistência de múltiplas chaves.

**Revogação via CRL:**
- Estender CRL para incluir `kid` revogados.
- Se `kid` aparece na CRL, é removido do Trust Store local (SDK consome CRL via Heimdall CDN).

**Fallback e Atualização:**
- **SDK (Client-Side):** Certificado da Root CA (`ca.crt`) embarcado no binário como Asset protegido. Certificate Pinning contra arquivo ou hash.
- **Atualização Rotina:** Via Store (Play Store / App Store / TMS).
- **Atualização On-Demand:** SDK busca novos Trust Anchors se `kid` desconhecido, verificado via Code Signing.
- **Services (Server-Side):** Injetado via ConfigMaps ou Vault Agent durante deploy. Atualização requer restart ou reload.

### 3.5 Modelo de Dados (Audit Log)

Tabela append-only em PostgreSQL Global para registro de todas as operações de PKI.

```sql
CREATE TABLE svalinn_audit_log (
    id              BIGSERIAL PRIMARY KEY,
    operation       VARCHAR(30) NOT NULL,           -- CERT_ISSUED, CERT_REVOKED, CERT_ROTATED, CA_ROTATED, RULE_SIGNED, MAP_SIGNED, BULK_REVOKE
    status          VARCHAR(20) NOT NULL,           -- SUCCESS, FAILED, PENDING
    idempotency_key VARCHAR(64) NOT NULL UNIQUE,
    cert_serial     VARCHAR(128),                   -- Serial do certificado (quando aplicável)
    subject_cn      VARCHAR(256),                   -- CN do certificado
    role            VARCHAR(30),                    -- MERCHANT, VALIDATOR, WORKLOAD
    merchant_id     VARCHAR(36),                    -- Merchant associado (quando aplicável)
    stamp_id        VARCHAR(36),                    -- Stamp associado (quando aplicável)
    issuer_cn       VARCHAR(256),                   -- CN da CA emissora
    algorithm       VARCHAR(20),                    -- ECDSA_P256, ECDSA_P384, Ed25519
    ttl_seconds     BIGINT,                         -- TTL atribuído ao certificado
    revocation_reason VARCHAR(50),                  -- KEY_COMPROMISE, MERCHANT_SUSPENDED, EXPIRED, MANUAL
    metadata        JSONB,                          -- Dados adicionais (activation_code_hash, ip, user_agent)
    trace_id        VARCHAR(64),                    -- W3C Trace Context (traceparent)
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- RBAC: role 'svalinn_writer' tem apenas INSERT. Nenhuma role tem UPDATE/DELETE.
-- Index para consultas operacionais:
CREATE INDEX idx_svalinn_audit_merchant ON svalinn_audit_log (merchant_id, created_at DESC);
CREATE INDEX idx_svalinn_audit_operation ON svalinn_audit_log (operation, created_at DESC);
CREATE INDEX idx_svalinn_audit_cert_serial ON svalinn_audit_log (cert_serial);
```

**Tabela Kafka Fallback:**

```sql
CREATE TABLE kafka_fallback (
    id              BIGSERIAL PRIMARY KEY,
    topic           VARCHAR(128) NOT NULL,          -- bifrost.security.certs
    key             VARCHAR(256),                   -- Partition key
    payload         JSONB NOT NULL,                 -- Evento serializado
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    sent_at         TIMESTAMPTZ                     -- NULL até ser enviado com sucesso
);

CREATE INDEX idx_kafka_fallback_pending ON kafka_fallback (created_at) WHERE sent_at IS NULL;
-- Drainer: SELECT ... WHERE sent_at IS NULL ORDER BY created_at LIMIT 100 FOR UPDATE SKIP LOCKED
```

**Tabela de Códigos de Ativação Consumidos:**

```sql
CREATE TABLE activation_codes_used (
    nonce           VARCHAR(64) PRIMARY KEY,
    merchant_id     VARCHAR(36) NOT NULL,
    device_type     VARCHAR(30) NOT NULL,
    consumed_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    cert_serial     VARCHAR(128) NOT NULL
);
CREATE INDEX idx_activation_codes_merchant ON activation_codes_used (merchant_id, consumed_at DESC);
-- Cleanup: DELETE WHERE consumed_at < NOW() - INTERVAL '90 days'
```

**Política de Retenção:**

| Tipo de Dado          | Storage                         | Retenção    | Justificativa                                         |
| :-------------------- | :------------------------------ | :---------- | :---------------------------------------------------- |
| **Audit Logs (Hot)**  | PostgreSQL Global               | 90 Dias     | Consulta imediata para incidentes recentes e suporte. |
| **Audit Logs (Cold)** | Object Storage (S3-compatible)  | 5 Anos      | Compliance regulatório (PCI-DSS / Bacen).             |
| **Kafka Fallback**    | PostgreSQL Global               | Transiente  | Drenado automaticamente. Cleanup após `sent_at` preenchido + 7 dias. |

### 3.6 Kafka Topics

**Publica:**

| Topic                        | Partition Key    | Eventos                                                         | Consumidores                  |
| :--------------------------- | :--------------- | :-------------------------------------------------------------- | :---------------------------- |
| `bifrost.security.certs`     | `merchant_id`    | `CertIssued`, `CertRevoked`, `CertRotated`, `BulkRevoked`      | Observabilidade, Reporting    |
| `bifrost.security.crl`       | `issuer_cn`      | `CRLGenerated`, `CRLPublished`, `EmergencyCertRevoked`         | Heimdall, Observabilidade     |
| `bifrost.security.artifacts` | `artifact_type`  | `ArtifactRevoked`, `ArtifactSuperseded`                        | Huginn, Muninn, Observabilidade |

**Consome:**

| Topic                            | Consumer Group          | Eventos Relevantes                                    | Ação                                     |
| :------------------------------- | :---------------------- | :---------------------------------------------------- | :--------------------------------------- |
| `bifrost.masterdata.changes`     | `svalinn-revocation`    | `MerchantSuspended`                                   | Bulk revocation de certificados          |
| `bifrost.masterdata.changes`     | `svalinn-validation`    | `MerchantUpdated`, `DeviceActivated`                  | Atualização de metadata em audit context |

### 3.7 Métricas e Alertas

**Métricas Técnicas (Infraestrutura):**

| Métrica                             | Tipo      | Descrição                                       | Alerta Threshold |
| :---------------------------------- | :-------- | :---------------------------------------------- | :--------------- |
| `svalinn_certs_issued_total`        | Counter   | Certificados emitidos. Labels: role, scheme     | —                |
| `svalinn_certs_revoked_total`       | Counter   | Certificados revogados. Labels: reason          | —                |
| `svalinn_cert_sign_latency_ms`      | Histogram | Latência de assinatura de certificado           | P99 > 500ms      |
| `svalinn_map_sign_latency_ms`       | Histogram | Latência de assinatura de mapa Heimdall         | P99 > 200ms      |
| `svalinn_rule_sign_latency_ms`      | Histogram | Latência de assinatura de routing rule          | P99 > 200ms      |
| `svalinn_crl_size_bytes`            | Gauge     | Tamanho atual da CRL                            | > 10MB           |
| `svalinn_crl_entries_count`         | Gauge     | Número de entradas na CRL                       | > 100k           |
| `svalinn_vault_seal_status`         | Gauge     | 0 = unsealed, 1 = sealed                        | = 1              |
| `svalinn_active_certs`              | Gauge     | Certificados ativos não expirados. Labels: role | —                |
| `svalinn_cert_expiry_days`          | Gauge     | Dias até expiração. Labels: cert_type           | < 7 dias         |
| `svalinn_validation_failures_total` | Counter   | Falhas de validação de certificado              | > 0 por minuto   |
| `svalinn_kafka_fallback_pending`    | Gauge     | Eventos pendentes na `kafka_fallback`           | > 0 por > 5 min  |
| `svalinn_ocsp_latency_ms`           | Histogram | Latência do OCSP responder                      | P99 > 50ms       |
| `svalinn_crl_delta_age_seconds`     | Gauge     | Idade da última CRL Delta publicada             | > 600s           |
| `svalinn_emergency_revocation_propagation_ms` | Histogram | Tempo entre publish e enforcement no ingress | P99 > 60s |
| `svalinn_rate_limit_rejections_total` | Counter | Requests rejeitados por rate limiting. Labels: caller, endpoint | > 10 por minuto |
| `svalinn_dr_drill_last_success_timestamp` | Gauge | Timestamp do último DR drill bem-sucedido | > 120 dias |
| `svalinn_trust_anchor_requests_total` | Counter | Requests ao endpoint trust-anchors. Labels: sdk_version | — |
| `svalinn_rule_policy_rejections_total` | Counter | Rules rejeitadas pela Rule Policy Engine | > 0 por hora |

**SLIs/SLOs:**

| Categoria           | SLI                                       | SLO         | Janela  |
| :------------------ | :---------------------------------------- | :---------- | :------ |
| **Disponibilidade** | Taxa de requisições de sign com sucesso   | 99.95%      | 30 dias |
| **Latência**        | Tempo de assinatura de certificado (P99)  | < 500ms     | 5 min   |
| **Freshness**       | Idade da CRL distribuída                  | < 1h        | 1h      |
| **Security**        | Taxa de validações bem-sucedidas na borda | > 99.9%     | 24h     |
| **Kafka Lag**       | Consumer lag no topic `masterdata.changes`| < 5s        | 5 min   |
| **OCSP**            | Latência do OCSP responder (P99)          | < 50ms      | 5 min   |
| **Emergency Revocation** | Tempo entre revogação e enforcement no ingress | < 60s | 1h |

**Alertas Críticos:**

| Alerta                        | Severidade | Condição                            | Ação                      |
| :---------------------------- | :--------- | :---------------------------------- | :------------------------ |
| `SvalinnVaultSealed`          | P1         | Vault sealed por > 5 min            | Iniciar Unseal Ceremony   |
| `SvalinnCertSignLatencyHigh`  | P2         | Latência P99 > 2s por > 10 min      | Escalar Vault/investigar  |
| `SvalinnCRLStale`             | P2         | CRL não atualizada por > 2h         | Verificar CRL Distributor |
| `SvalinnCertExpiringCA`       | P1         | CA Intermediate expira em < 30 dias | Iniciar rotação planejada |
| `SvalinnBulkRevocationFailed` | P2         | Falha em revogação em massa         | Retry manual / investigar |
| `SvalinnKafkaFallbackGrowing` | P2         | `kafka_fallback` > 100 eventos pendentes por > 10 min | Verificar Kafka Global |
| `SvalinnOCSPLatencyHigh`      | P2         | OCSP P99 > 200ms por > 5 min        | Investigar Vault/OCSP cache |
| `SvalinnEmergencyRevocationSlow` | P1      | Emergency revocation > 5 min        | Verificar Kafka + ingress sidecars |
| `SvalinnDRDrillOverdue`       | P2         | Último DR drill > 120 dias          | Agendar DR drill          |
| `SvalinnRulePolicyRejection`  | P2         | Rule rejeitada pela policy engine   | Investigar pipeline CI/CD |

### 3.8 Observabilidade

- **Tracing:** W3C Trace Context (`traceparent`) propagado em todas as requisições REST e eventos Kafka. Exportado via OTEL Exporter para Tempo/Jaeger. Campo `trace_id` persistido na tabela `svalinn_audit_log` para correlação.
- **Logs:** JSON estruturado com correlação por `trace_id`, `merchant_id`, `cert_serial`, `operation`. Quarkus `quarkus-logging-json`.
- **Métricas:** RED Method — Rate (certs emitidos/s), Errors (falhas de sign/revoke), Duration (p50/p95/p99 de sign). Prometheus + Thanos.
- **Trust Chain Dashboard:** Dashboard Grafana correlacionando certificados emitidos vs ativos vs revogados, mapas assinados vs validados vs rejeitados, rules assinadas vs aplicadas vs rejeitadas, CRL freshness por região, validation failures por tipo.
- **Distributed Trace for PKI Operations:** W3C Trace Context propaga desde onboarding (Muninn → Svalinn → Vault) até primeira transação (Muninn → Ingress → Huginn). Um único trace cobre: geração de chave → CSR → emissão → handshake mTLS → transação.
- **Synthetic Probe:** Probe sintético executando fluxo completo a cada 5 min em staging. Ativa device → obtém certificado → consulta topologia → valida assinatura → executa transação → verifica mTLS. Falha gera alerta P2.

### 3.9 Rate Limiting e Proteção contra Abuso

**Rate Limits por Role/Caller:**

| Tipo de Request         | Limite Global | Burst  | Descrição                                        |
| :---------------------- | :------------ | :----- | :----------------------------------------------- |
| Onboarding (device)     | 100 req/s     | 200    | Certificate signing para novos dispositivos      |
| Artifact signing        | 10 req/s      | 20     | Por caller (label via SPIFFE ID)                |
| Revocation              | 50 req/s      | 500    | Incluindo bulk revocation                       |
| Admin endpoints         | 10 req/s      | —      | Por usuário autenticado                         |

**Implementação:**
- Quarkus SmallRye Fault Tolerance (`@RateLimit`) ou API Gateway com quotas por SPIFFE ID (extraído do mTLS).

**Circuit Breaker no Vault:**
- Se Vault latência > 2s, ativa circuit breaker.
- Retorna 503 para novos requests de assinatura (evita cascata).
- Operações de revogação prioritárias (fila separada).

**Métricas:**
- `svalinn_rate_limit_rejections_total` (counter, labels: caller, endpoint).
- Alerta se > 10/min (indica possível abuso ou pipeline descontrolada).

---

## 4. Contratos de Dados (Referência)

### 4.1 Certificate Authority API (Protobuf)

```protobuf
syntax = "proto3";
package bifrost.svalinn.ca.v1;

service AuthorityService {
  // Solicita assinatura de um CSR (Certificate Signing Request)
  rpc SignCertificate(SignCertificateRequest) returns (SignCertificateResponse);

  // Solicita revogação de um certificado
  rpc RevokeCertificate(RevokeCertificateRequest) returns (RevokeCertificateResponse);

  // Solicita assinatura de artefato (mapa ou rule)
  rpc SignArtifact(SignArtifactRequest) returns (SignArtifactResponse);

  // Verifica status de certificado (OCSP)
  rpc CheckCertificateStatus(CheckStatusRequest) returns (CheckStatusResponse);

  // Retorna trust anchors ativos para descoberta dinâmica
  rpc GetTrustAnchors(TrustAnchorsRequest) returns (TrustAnchorsResponse);

  // Revoga artefato assinado (mapa, rule)
  rpc RevokeArtifact(RevokeArtifactRequest) returns (RevokeArtifactResponse);
}

message SignCertificateRequest {
  bytes csr = 1;                    // PKCS#10 CSR (PEM/DER)
  string role = 2;                  // "MERCHANT", "VALIDATOR", "WORKLOAD"
  map<string, string> metadata = 3; // ActivationCode, CellID, StampID, etc.
}

message SignCertificateResponse {
  bytes certificate = 1;            // X.509 Certificate (PEM)
  bytes ca_chain = 2;               // Cadeia completa de confiança
  int64 expires_at = 3;             // Timestamp de expiração
}

message SignArtifactRequest {
  bytes payload_hash = 1;           // SHA-256 hash do artefato
  string artifact_type = 2;         // "TOPOLOGY_MAP", "ROUTING_RULE"
  string artifact_version = 3;      // Versão do artefato
  string author_id = 4;             // ID do autor (OIDC claim do CI/CD service account)
  repeated string approvers = 5;    // Lista de IDs dos revisores aprovadores
}

message SignArtifactResponse {
  bytes signature = 1;              // ES256 signature
  string key_id = 2;               // KID da chave usada
  int64 signed_at = 3;             // Timestamp da assinatura
}
```

### 4.2 Eventos Kafka (Schemas)

```json
// Topic: bifrost.security.certs — Evento CertIssued
{
  "event_type": "CertIssued",
  "event_id": "uuid-v4",
  "timestamp": "2026-03-14T10:30:00Z",
  "trace_id": "00-abc123-def456-01",
  "data": {
    "cert_serial": "AB:CD:EF:12:34",
    "subject_cn": "device-M-123-PoA-01",
    "role": "MERCHANT",
    "merchant_id": "M-123",
    "algorithm": "ECDSA_P256",
    "ttl_seconds": 7776000,
    "issuer_cn": "Bifrost Intermediate CA v2"
  }
}

// Topic: bifrost.security.certs — Evento CertRevoked
{
  "event_type": "CertRevoked",
  "event_id": "uuid-v4",
  "timestamp": "2026-03-14T11:00:00Z",
  "trace_id": "00-abc789-ghi012-01",
  "data": {
    "cert_serial": "AB:CD:EF:12:34",
    "reason": "MERCHANT_SUSPENDED",
    "merchant_id": "M-123",
    "bulk_operation_id": "uuid-bulk-op"
  }
}

// Topic: bifrost.security.crl — Evento EmergencyCertRevoked
{
  "event_type": "EmergencyCertRevoked",
  "event_id": "uuid-v4",
  "timestamp": "2026-03-14T11:05:00Z",
  "trace_id": "00-xyz999-ijk333-01",
  "data": {
    "cert_serial": "AB:CD:EF:12:34",
    "merchant_id": "M-123",
    "reason": "FRAUD_DETECTED",
    "urgency": "CRITICAL"
  }
}

// Topic: bifrost.security.artifacts — Evento ArtifactRevoked
{
  "event_type": "ArtifactRevoked",
  "event_id": "uuid-v4",
  "timestamp": "2026-03-14T11:10:00Z",
  "trace_id": "00-def111-lmn444-01",
  "data": {
    "artifact_type": "ROUTING_RULE",
    "artifact_version": "v2.1.3",
    "kid": "svalinn-sign-2026a",
    "reason": "MALICIOUS_RULE_DETECTED"
  }
}
```

### 4.3 SPIFFE ID Format

Identificador padronizado (URI) embutido no certificado:

| Tipo        | Formato SPIFFE ID                                         | Exemplo                                                       |
| :---------- | :-------------------------------------------------------- | :------------------------------------------------------------ |
| Device      | `spiffe://bifrost.io/merchant/{id}/device/{device_id}`    | `spiffe://bifrost.io/merchant/M-123/device/PoA-01`            |
| Workload    | `spiffe://bifrost.io/cell/{cell_id}/service/{service}`    | `spiffe://bifrost.io/cell/cell-br-01/service/huginn`          |
| Validator   | `spiffe://bifrost.io/stamp/{stamp_id}/validator`          | `spiffe://bifrost.io/stamp/stamp-br-01/validator`             |

### 4.4 Glossário Ubíquo

| Termo                   | Definição                                                                                                       |
| :---------------------- | :-------------------------------------------------------------------------------------------------------------- |
| **Svalinn**             | O "Escudo". Autoridade Certificadora (CA) que emite certificados digitais.                                      |
| **mTLS**                | Mutual TLS. Cliente e Servidor apresentam certificados X.509 para provar identidade.                            |
| **CSR**                 | Certificate Signing Request. Arquivo com Chave Pública, enviado ao Svalinn para assinatura.                     |
| **Secure Enclave**      | Área de hardware do dispositivo onde a Chave Privada é gerada e nunca sai.                                      |
| **CRL / OCSP**          | Mecanismos de revogação para invalidar certificados comprometidos antes da expiração.                           |
| **Shamir (SSS)**        | Shamir's Secret Sharing. Divide um segredo em partes distribuídas, exigindo quórum mínimo (3 de 5).             |
| **Offline Root CA**     | CA Raiz mantida desconectada da rede (air-gapped) para segurança máxima.                                        |
| **Validator ID**        | Identidade especial para Stamp com direito de escrita em logs de auditoria (RBAC criptográfico).                |
| **Release Key**         | Chave de sistema para assinar pacotes de configuração (Regras JSON, Mapas) via CI/CD.                           |

---

## 5. Jornadas

### 5.1 — Onboarding (Ativação de Dispositivo)

Único momento em que autenticação humana (ActivationCode) é necessária para "bootstrapar" a confiança. Keycloak foi removido do path crítico — validação agora é criptográfica (Ed25519) via Vanir.

> **Pré-requisito:** Merchant previamente criado no [Vanir](vanir.md) pelo backoffice. Vanir gera ActivationCode assinado (Ed25519) e entrega ao lojista. Para o fluxo completo de onboarding (incluindo criação de Merchant e provisionamento de célula), consulte a seção 11.2 do [ARCHITECTURE-OVERVIEW](../ARCHITECTURE-OVERVIEW.legacy.md).

```mermaid
sequenceDiagram
    autonumber
    participant User as 👤 Lojista
    participant SDK as 📱 Muninn (SDK)
    participant Svalinn as 🛡️ Svalinn API
    participant Vanir as 🔮 Vanir
    participant Vault as 🔐 HashiCorp Vault

    Note over User, SDK: 1. Instalação e Ativação
    User->>SDK: Digita Código de Ativação

    Note over SDK: 2. Geração de Chaves (Hardware)
    SDK->>SDK: GenerateKeyPair() → (PrivKey, PubKey)
    SDK->>SDK: CreateCSR(PubKey, DeviceInfo)

    Note over SDK, Svalinn: 3. Emissão de Identidade
    SDK->>Svalinn: POST /sign (CSR + ActivationCode)

    Note over Svalinn: 4. Validação Criptográfica (sem Keycloak)
    Svalinn->>Svalinn: Verify Ed25519 Signature (Vanir public key)
    Svalinn->>Svalinn: Check expires_at (TTL: 72h)
    Svalinn->>Svalinn: INSERT activation_codes_used (nonce) ON CONFLICT DO NOTHING
    Svalinn->>Svalinn: Abort if INSERT did not return row

    Svalinn->>Vanir: GetMerchantStatus("M-123")
    Vanir-->>Svalinn: Active

    Note over Svalinn, Vault: 5. Assinatura Delegada
    Svalinn->>Vault: Write PKI/Sign (CSR, TTL=Configured)
    Vault-->>Svalinn: Certificado X.509 Assinado

    Svalinn->>Svalinn: UPDATE activation_codes_used SET cert_serial
    Svalinn->>Svalinn: INSERT svalinn_audit_log (CERT_ISSUED)
    Svalinn->>Svalinn: Kafka publish CertIssued (ou kafka_fallback)

    Svalinn-->>SDK: Retorna Certificado + Chain

    Note over SDK: 6. Armazenamento Seguro
    SDK->>SDK: SaveToKeychain(Cert + PrivKey)
```

### 5.2 — Emissão de Validator ID (Novo Stamp)

```mermaid
sequenceDiagram
    autonumber
    participant Sindri as 🔥 Sindri (Provisioner)
    participant Stamp as 🧭 New Stamp
    participant Svalinn as 🛡️ Svalinn Core
    participant Vault as 🔐 Vault (CA)

    Note over Sindri, Stamp: Provisionamento de Novo Stamp
    Sindri->>Stamp: Boot(JoinToken)
    Stamp->>Stamp: Generate KeyPair (Ed25519)
    Stamp->>Svalinn: CSR(CN=stamp-br-01, Role=VALIDATOR)

    Note over Svalinn: Validação de Autoridade
    Svalinn->>Svalinn: ValidateJoinToken(JoinToken)
    Svalinn->>Vault: Sign(CSR, Extensions=[OID_VALIDATOR])
    Vault-->>Svalinn: Certificate (X.509 + VALIDATOR flag)

    Svalinn->>Svalinn: INSERT svalinn_audit_log (CERT_ISSUED, role=VALIDATOR)

    Svalinn-->>Stamp: Validator Certificate
    Note right of Stamp: Stamp agora pode escrever<br/>em logs de auditoria<br/>append-only (RBAC cripto).
```

### 5.3 — Fluxo Transacional Zero Trust (mTLS)

Demonstra como a transação ocorre sem login, utilizando identidade mTLS e assinatura de payload.

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 Muninn
    participant Ingress as 🚪 Ingress Controller (mTLS Terminator)
    participant Huginn as 🐦 Huginn (App)

    Note over SDK: Início da Transação
    SDK->>SDK: Assina Payload (SHA256 com PrivKey)

    Note over SDK, Ingress: Handshake TCP/TLS
    SDK->>Ingress: ClientHello + Certificate
    Ingress->>Ingress: Validate(Certificate) via Root CA + CRL cache

    alt Certificado Inválido / Revogado
        Ingress--xSDK: TLS Alert: Bad Certificate (Conexão Cai)
    else Certificado Válido
        Ingress->>Ingress: Extrai MerchantID do Certificado
        Ingress->>Huginn: Forward Request (Header: X-Merchant-ID)
    end

    Note over Huginn: Processamento de Negócio
    Huginn->>Huginn: Valida Assinatura do Payload (Integridade)
    Huginn-->>SDK: 200 OK (Authorized)
```

### 5.4 — Assinatura de Mapa de Topologia (Heimdall)

```mermaid
sequenceDiagram
    autonumber
    participant Heimdall as 🔭 Heimdall
    participant Svalinn as 🛡️ Svalinn Core
    participant Vault as 🔐 Vault

    Note over Heimdall: Mapa atualizado (CellUp event)
    Heimdall->>Svalinn: POST /api/v1/artifacts/sign (map_hash, type=TOPOLOGY_MAP)

    Svalinn->>Vault: Sign(hash, ES256)
    Vault-->>Svalinn: Signature + KID

    Svalinn->>Svalinn: INSERT svalinn_audit_log (MAP_SIGNED)
    Svalinn-->>Heimdall: {signature, key_id, signed_at, expires_at}

    Note over Heimdall: Mapa publicado com assinatura
```

### 5.5 — Rotação de CA Intermediária (Planned Rotation)

Processo automatizado de renovação da CA Intermediária sem downtime.

```mermaid
sequenceDiagram
    participant Scheduler as ⏰ Scheduler
    participant Svalinn as 🛡️ Svalinn Core
    participant Vault as 🔐 Vault (Root)
    participant Issuer as 📋 Svalinn Issuer (Regional)

    Note over Scheduler, Vault: 1. Geração de Nova CA
    Scheduler->>Svalinn: TriggerRotation(Type=Intermediate)
    Svalinn->>Vault: GenerateKey(ECDSA P-384)
    Svalinn->>Vault: SignIntermediate(CSR)
    Vault-->>Svalinn: New CA Certificate

    Note over Svalinn, Issuer: 2. Distribuição (Trust Anchor Update)
    Svalinn->>Svalinn: Publish(NewCA) to Discovery
    Issuer->>Svalinn: Watch(TrustBundle)
    Svalinn-->>Issuer: Update(TrustBundle + NewCA)

    Note right of Issuer: Issuers passam a confiar<br/>na CA antiga E na nova<br/>(overlap period).
```

### 5.6 — Rotação de Root CA (Break-glass Procedure)

Procedimento de emergência para rotação da Root CA em caso de comprometimento.

1. **Trigger:** Decisão do CISO ou Comitê de Crise.
2. **Cerimônia:** Execução de script de rotação no Vault (requer Quórum de Operadores — Unseal + privilégio Root).
3. **Cross-Signing:** Nova Root assina a antiga (se possível) para transição suave, ou cadeia limpa.
4. **Distribuição:** Apps Móveis via Stores (novo Trust Store no binário). Serviços internos via ConfigMap/Secret global. Issuers regionais via reload automático.

> **Impacto:** Rotação de raiz é disruptiva. O processo deve garantir que a nova raiz seja distribuída _antes_ de invalidar a antiga, num período de sobreposição (overlap).

### 5.7 — Unseal Ceremony (Runbook)

> **Nota v7.0:** Com Cloud KMS auto-unseal, esta cerimônia é necessária apenas como break-glass (ex: KMS indisponível, migração cross-cloud). No dia-a-dia, o Vault faz auto-unseal via KMS do cloud provider.

> **Procedimento Crítico:** O Unseal requer coordenação entre 3 operadores autorizados.

```mermaid
flowchart TD
    Start(("Alert: Vault Sealed")) --> Ops{"3 Operators Ready?"}

    Ops -- "No" --> Wait["Wait Team"]
    Ops -- "Yes" --> Op1["Operator 1: Insert Share 1"]
    Op1 --> Check1{"Threshold Met (1/3)?"}

    Check1 -- "No" --> Op2["Operator 2: Insert Share 2"]
    Op2 --> Check2{"Threshold Met (2/3)?"}

    Check2 -- "No" --> Op3["Operator 3: Insert Share 3"]
    Op3 --> Unseal["Vault Unsealed!"]

    Unseal --> HealthCheck["System Health Check"]
    HealthCheck --> End(("Service Restored"))
```

**Pré-requisitos:** 3 operadores com shares Shamir (de 5 distribuídos), acesso à rede do Control Plane, ticket de mudança aprovado (P1/P2).

**Procedimento:**

```bash
# Operador 1
vault operator unseal <share-1>

# Operador 2 (após sucesso do 1)
vault operator unseal <share-2>

# Operador 3 (após sucesso do 2)
vault operator unseal <share-3>

# Verificar status
vault status
# Expected: Sealed: false, HA Enabled: true, HA Mode: active/standby
```

**Validação Pós-Unseal:** Vault status = Unsealed → Svalinn Core health check = OK → Emissão de certificado de teste → Métricas Prometheus normais → Kafka consumer lag = 0.

---

## 6. Jornadas de Sincronização (Eventos Kafka)

### 6.1 — Bulk Revocation (Merchant Suspenso)

**Trigger:** Evento Kafka `MerchantSuspended` no topic `bifrost.masterdata.changes`
**Origem:** [Vanir](vanir.md) (suspensão de merchant)
**Destino:** Svalinn Core → Vault (revogação) + PostgreSQL Global (audit)

```mermaid
sequenceDiagram
    participant Vanir as 🔮 Vanir (Core)
    participant Kafka as 📨 Kafka Global
    participant Svalinn as 🛡️ Svalinn Core
    participant DB as 🐘 PostgreSQL Global
    participant Vault as 🔐 Vault

    Note over Vanir: Trigger: Suspend Merchant
    Vanir->>Kafka: Publish(MerchantSuspended, {merchant_id})

    Kafka->>Svalinn: Consume(MerchantSuspended) [group: svalinn-revocation]

    Note over Svalinn: Batch Processing
    Svalinn->>DB: SELECT cert_serial FROM svalinn_audit_log<br/>WHERE merchant_id=? AND operation='CERT_ISSUED'<br/>AND cert_serial NOT IN (revoked serials)
    DB-->>Svalinn: [Serial1, Serial2... SerialN]

    loop Para cada Serial
        Svalinn->>Vault: Revoke(Serial)
        Svalinn->>DB: INSERT svalinn_audit_log (CERT_REVOKED, reason=MERCHANT_SUSPENDED)
    end

    Svalinn->>Kafka: Publish(BulkRevoked, {merchant_id, count})
    Note right of Svalinn: Se Kafka falhar → kafka_fallback
```

**Impacto:** Todos os certificados do merchant são revogados. Na próxima geração de CRL (< 1h conforme SLO), ingress controllers e sidecars param de aceitar conexões desses dispositivos. Dispositivos ativos recebem `TLS Alert: Bad Certificate`.

**Contingência:** Se Kafka indisponível durante suspensão, o evento fica retido no Kafka (durabilidade at-rest). Quando Svalinn reconecta, processa o backlog. Latência de revogação pode exceder SLO de freshness da CRL nesse cenário.

### 6.2 — Distribuição de CRLs

**CRL Base:**
- Publicada a cada 24h (full list de certificados revogados).
- Gerada por CRL Distributor consultando Vault.
- Upload para Object Storage em path público.
- Publica evento `CRLPublished` no Kafka topic `bifrost.security.crl`.

**CRL Delta (RFC 5280 §5.2.4):**
- Publicada a cada 5 min (apenas novos revogados desde última base).
- Ingress controllers aplicam deltas sobre CRL base cacheada.
- Reduz overhead de transferência mantendo freshness.
- Métrica: `svalinn_crl_delta_age_seconds` — alerta se > 600s.

**Emergency Revocation Push:**
- Para cenários P0 (ex: fraude ativa em device), evento `EmergencyCertRevoked` no Kafka topic `bifrost.security.crl`.
- Ingress controllers (via sidecar) consomem e adicionam serial à blocklist local imediatamente.
- Zero espera pelo ciclo de CRL — revogação efetiva em < 1 min.
- Métrica: `svalinn_emergency_revocation_propagation_ms` — P99 < 60s.

**OCSP Stapling:**
- Ingress controllers consultam OCSP responder e anexam resposta no TLS handshake.
- SDK não precisa fazer chamadas adicionais — resposta OCSP vem no handshake.
- OCSP responder cacheado com TTL 5 min (balanceia entre freshness e carga).

**Distribuição:**
- [Heimdall](heimdall.md) propaga CRLs via CDN.
- Ingress controllers fazem pull periódico das CRLs atualizadas.

### 6.3 — Assinatura de Routing Rules

**Trigger:** Engineer push de Rules JSON via CI/CD
**Origem:** Pipeline CI/CD → Svalinn Core
**Destino:** Kafka → [Huginn](huginn.md)

**Fluxo com Governance:**

1. **Approval Gate:** Pipeline CI/CD exige aprovação de 2 revisores (quorum 2-of-N) antes de enviar para Svalinn. Git-based approval (PR com required reviewers) em branch protegida.

2. **Rule Policy Engine:** Svalinn valida regra contra políticas de segurança antes de assinar:
   - Regra não pode rotear 100% do tráfego para um único adquirente (threshold configurável)
   - Regra não pode alterar roteamento de merchants com flag `high_risk`
   - Diff da regra anterior: mudanças que excedem threshold (ex: > 30% merchants afetados) requerem flag `bulk_change=true`, senão rejeitada

3. **Assinatura Delegada:** Se valida, Svalinn assina hash (ES256 via Vault).

4. **Audit Trail:** Request inclui `author_id` (OIDC claim do CI/CD service account) e `approvers` (lista de IDs dos revisores). Persistidos em `svalinn_audit_log` junto com evento `RULE_SIGNED`.

5. **Publicação:** Rules + assinatura publicados no Kafka (ou entregues via Vanir como `MasterDataChanged`).

6. **Consumo:** Huginn consome e verifica assinatura antes de aplicar. Regra com assinatura inválida: rejeitada, alerta P2 disparado.

**Rejeições de Policy:**
- Métrica: `svalinn_rule_policy_rejections_total` — alerta se > 0 por hora.
- Regra assinada sem `approvers` → alerta P2.
- Regra com `bulk_change=true` → notificação ao canal de segurança.

### 6.4 — Notificação de Eventos de Segurança

**Trigger:** Qualquer operação de PKI (emissão, revogação, rotação)
**Origem:** Svalinn Core
**Destino:** Kafka topic `bifrost.security.certs` → Observabilidade / Reporting

**Fluxo:**

1. Após INSERT na `svalinn_audit_log`, Svalinn publica evento no Kafka.
2. Se Kafka indisponível, persiste na tabela `kafka_fallback`.
3. Drainer automático (`@Scheduled`, intervalo 5s) drena `kafka_fallback` quando Kafka retorna.
4. Consumer no Stamp-MGMT persiste no PostgreSQL Reporting para dashboards.

### 6.5 — Revogação de Artefatos Assinados

**Artifact Revocation List (ARL):**
- Análogo à CRL, publicada no Object Storage com lista de `artifact_type + artifact_version + kid` revogados.
- Huginn e Muninn consultam ARL antes de aplicar artefato.

**Emergency Override via Kafka:**
- Evento `ArtifactRevoked` no topic `bifrost.security.artifacts`.
- Huginn consome e remove imediatamente a regra do cache compartilhado (Dragonfly L2).
- Muninn consome (via Heimdall CDN ou push) e descarta mapa revogado.

**Force Version (Revogação Implícita):**
- Svalinn publica artefato com flag `supersedes=[version_list]`.
- Consumidor, ao receber novo artefato, invalida todas as versões listadas.
- Funciona como revogação implícita sem evento separado.

**Endpoint de Verificação:**
- `GET /api/v1/artifacts/status?type=ROUTING_RULE&version=X` — retorna `ACTIVE` ou `REVOKED`.
- Huginn pode consultar periodicamente (polling) ou reagir a eventos Kafka (push).

---

## 7. Dependências

### Hard (Obrigatórias)

- HashiCorp Vault (incapacidade total de assinar certificados se indisponível)
- PostgreSQL Global (audit log — operação continua sem, mas perde compliance. Escrita em `kafka_fallback` também afetada)

### Soft (Degradáveis)

- [Vanir](vanir.md) (validação de status do Merchant no onboarding — retry pelo lojista)
- Keycloak (autenticação de humanos em Portal/Backoffice — não afeta onboarding nem fluxo transacional)
- Kafka Global (eventos de segurança + bulk revocation — `kafka_fallback` absorve indisponibilidade para publicação. Consumo de `MerchantSuspended` pausado até reconexão)
- SPIFFE/SPIRE (workload identity — pods existentes mantêm certificados válidos)
- [Heimdall](heimdall.md) (distribuição de CRLs — ingress controllers usam última CRL cacheada)
- Object Storage (upload de CRLs e cold archive — operação continua, CRLs não atualizadas no storage)

### Contingência

- Ingress controllers e sidecars validam localmente via CRLs cacheadas (Svalinn Core offline não para transações)
- Vault HA com Raft consensus (failover automático < 60s)
- Unseal Ceremony como procedimento de recuperação (< 15 min)
- `kafka_fallback` absorve indisponibilidade do Kafka (mesmo padrão do Huginn/Vanir)

---

## 8. Interfaces (Resumo de Endpoints)

### Endpoints Expostos (REST/JSON)

| Endpoint                            | Método | Descrição                        | SLO Latência (p99) | SLO Disponibilidade |
| :---------------------------------- | :----- | :------------------------------- | :------------------ | :------------------ |
| `/api/v1/certificates/sign`         | POST   | Emissão de certificado via CSR   | < 500ms             | 99.95%              |
| `/api/v1/certificates/{id}/revoke`  | POST   | Revogação de certificado         | < 500ms             | 99.95%              |
| `/api/v1/certificates/{id}/rotate`  | POST   | Rotação de certificado           | < 500ms             | 99.95%              |
| `/api/v1/crl/{issuer}`              | GET    | Certificate Revocation List      | < 200ms             | 99.99%              |
| `/api/v1/artifacts/sign`            | POST   | Assinatura de artefato (mapa/rule) | < 200ms           | 99.95%              |
| `/api/v1/ocsp`                      | GET    | OCSP Responder (RFC 6960)        | < 50ms              | 99.99%              |
| `/api/v1/trust-anchors`             | GET    | Trust Anchor Discovery (chaves públicas ativas) | < 200ms | 99.99% |
| `/api/v1/artifacts/status`          | GET    | Status de artefato (ACTIVE/REVOKED) | < 100ms        | 99.95%              |
| `/api/v1/artifacts/{id}/revoke`     | POST   | Revogação de artefato assinado   | < 200ms             | 99.95%              |
| `/admin/audit/events`               | GET    | Consulta de audit log            | < 500ms             | 99.9%               |

**Headers obrigatórios:**

| Header | Formato | Descrição |
| :--- | :--- | :--- |
| `X-Bifrost-Idempotency-Key` | UUIDv4 ou string até 64 chars | Garantia de exactly-once em sign/revoke |
| `traceparent` | W3C Trace Context | Propagação de trace distribuído |

### Consome (Requires)

| Origem                  | Interface                            | Protocolo      | Propósito                                        |
| :---------------------- | :----------------------------------- | :------------- | :----------------------------------------------- |
| HashiCorp Vault         | Vault API                            | HTTPS          | Backend de PKI — assinatura de CSRs e artefatos  |
| [Vanir](vanir.md)       | REST API                             | HTTPS          | Validação de status do Merchant na ativação      |
| Keycloak                | OIDC/REST                            | HTTPS          | Autenticação de humanos (Portal, Backoffice, APIs admin). Não participa do onboarding de devices. |
| PostgreSQL Global       | JDBC                                 | SQL            | Audit log de operações + kafka_fallback          |
| Object Storage          | S3 API                               | HTTPS          | Upload de CRLs, Root Certs e cold archive        |
| Kafka Global            | Consumer: `bifrost.masterdata.changes` | Kafka protocol | Eventos de suspensão de Merchant (Vanir)       |
| Kafka Global            | Producer: `bifrost.security.*`       | Kafka protocol | Publicação de eventos de segurança               |

---

## 9. Testing e Chaos Engineering

### 9.1 Estratégia de Testes

| Nível           | O Que Testa                                                                      | Ferramentas                                | Cobertura Alvo            |
| :-------------- | :------------------------------------------------------------------------------- | :----------------------------------------- | :------------------------ |
| **Unitário**    | Lógica de validação de CSR, políticas de TTL, parsing de certificados            | JUnit 5 + Mockito + AssertJ                | ≥ 80% do domínio          |
| **Integração**  | Svalinn ↔ Vault (sign/revoke), Svalinn ↔ PG (audit), Svalinn ↔ Kafka (events)  | Quarkus @QuarkusTest + Testcontainers      | Todos os adapters          |
| **Contrato**    | Contratos REST entre Svalinn ↔ Heimdall, Svalinn ↔ Muninn, Svalinn ↔ Huginn    | Pact (Consumer-Driven Contracts)           | Todos os pares de serviço  |
| **E2E**         | Fluxo completo: Onboarding (CSR → cert) → mTLS → transação                      | Staging + Vault dev mode                   | Onboarding, rotação, revogação |
| **Segurança**   | mTLS enforcement, certificados expirados/revogados, Vault sealed behavior        | OWASP ZAP + Trivy + Snyk                   | Pipeline CI/CD             |
| **Chaos: Emergency Revocation** | OCSP + CRL Delta + Kafka push propagam revogação em < 60s | Emergency cert revoked → ingress rejects within 60s | —  |

### 9.2 Cenários de Chaos Engineering

| Cenário                                       | O Que Validar                                                      | Critério de Sucesso                                                      |
| :-------------------------------------------- | :----------------------------------------------------------------- | :----------------------------------------------------------------------- |
| **Kill Vault cluster (5 min)**                | Emissão pausada, validação continua via CRL cache                  | Zero impacto em transações. Onboarding retry funciona após recovery.     |
| **Vault sealed inesperadamente**              | Alerta P1 dispara, Unseal Ceremony executável                      | Alerta < 1 min. Recovery < 15 min via Unseal.                            |
| **Expirar CA Intermediária**                  | Rotação automática executa, overlap de confiança funciona          | Zero rejeição de certificados válidos durante overlap.                   |
| **Bulk revocation de 10k certificados**       | Performance de revogação em batch, CRL gerada corretamente          | Revogação completa < 5 min. CRL atualizada < 1h (SLO).                  |
| **Kill Kafka Global**                         | `kafka_fallback` absorve eventos, bulk revocation pausada          | Zero eventos perdidos. Drainer reprocessa ao reconectar.                 |
| **Particionar Stamp-MGMT do Stamp Regional**  | Stamp Regional transaciona com CRLs cacheadas                     | Zero impacto em transações. Onboarding pausado até reconexão.            |
| **Certificado revogado tenta conexão mTLS**   | Ingress controller rejeita no handshake TLS                        | `TLS Alert: Bad Certificate`. Nenhum request chega ao Huginn.            |
| **Emergency revocation de device (fraude)**   | OCSP + CRL Delta + Kafka push convergem em < 60s                  | Dispositivo rejeitado em < 60s após revogação.                          |
| **Kill OCSP Responder (5 min)**               | Ingress controllers usam OCSP cache (5 min TTL), validação continua | Zero impacto em transações. Alerta P2 dispara.                           |
| **Routing rule maliciosa publicada**          | Rule Policy Engine rejeita antes de assinar                        | Rule não assinada. Alerta P2 dispara.                                   |
| **Vault KMS indisponível**                    | Vault permanece unsealed (já operando). Se restart necessário, Shamir break-glass | Zero impacto se Vault não reiniciar. < 15 min recovery se Shamir necessário. |
| **Compromised node SiP extraction**           | Dados no PVC criptografados com AES-256-GCM                       | Dados ilegíveis sem KEK do Vault Transit.                               |
| **DR drill: restore Vault from snapshot**     | Snapshot restaurado em < 1h, CA funcional                         | Certificado de teste emitido com sucesso.                              |

### 9.3 ADRs Relevantes

| ID          | Título                        | Decisão                                                                      |
| :---------- | :---------------------------- | :--------------------------------------------------------------------------- |
| ADR-SEC-001 | Svalinn como PKI Global       | Define Svalinn como autoridade central de identidade Zero Trust.             |
| ADR-SEC-002 | Cloud KMS Auto-Unseal + Shamir (break-glass) | Cloud KMS como seal type padrão multi-cloud. Shamir preservado como fallback. HSM dedicado como escalação condicional. |
| ADR-SEC-003 | Offline Root CA               | Hierarquia de confiança com Root CA air-gapped.                              |
| ADR-SEC-004 | Validação Descentralizada     | Ingress controllers e sidecars validam localmente sem depender do Svalinn.   |
| ADR-SEC-005 | Onboarding via CSR            | Geração de chaves no Secure Enclave, assinatura via CSR.                     |
| ADR-SEC-006 | Renovação Automática          | Rotação iniciada pelo SDK para evitar expiração.                             |
| ADR-SEC-007 | Fluxo Zero Trust              | mTLS + assinatura de payload. Elimina tokens de sessão.                      |
| ADR-SEC-008 | Governança e Revogação        | Auditoria append-only em PostgreSQL e CRLs para bloqueio rápido.            |
| ADR-SEC-009 | API REST                      | Contrato via REST/OpenAPI para gestão de certificados e assinatura de artefatos. |
| ADR-SEC-010 | Validator IDs como RBAC       | Identidades com OID VALIDATOR para autorização de escrita em logs append-only. Substitui consenso PoA do ledger removido (ADR-024). |
| ADR-SEC-011 | Crypto Agility Framework      | Abstração de algoritmos com suporte a `alg`/`kid` versionado. Roadmap para ML-DSA-65 (pós-quântico). |
| ADR-SEC-012 | Keycloak removido do onboarding | ActivationCode assinado pelo Vanir (Ed25519). Keycloak restrito a autenticação de humanos (admin). |