# Muninn — Architecture Overview

> **Versão:** 3.0.0 | **Última atualização:** Fevereiro 2026
> **Migrado de:** Muninn v1 (ARCHITECTURE-OVERVIEW.md + 3 component docs)
> **Referência global:** [PLATFORM-ARCHITECTURE.md](../../PLATFORM-ARCHITECTURE.md)

## 1. Sumário Executivo

**Muninn** é o Smart SDK da plataforma Bifrost — a única porta de entrada para clientes de pagamento. Implementa roteamento client-side (CSLB), mantém resiliência offline via Store & Forward, e executa verificação Merkle de provas criptográficas. Desenvolvido para 5 plataformas: Android (Kotlin), iOS (Swift), Linux embarcado (C++17), Node.js (TypeScript) e Backend (Go). O SDK segue o padrão **Thin Client**: transporta dados brutos sem lógica de negócio, deixando toda a inteligência no backend Huginn. Implementa Zero Trust na borda via mTLS com chaves geradas em Secure Enclaves.

## 2. Componentes e Deploy

| SDK | Linguagem | Plataforma Alvo | Responsabilidade | Status |
|-----|-----------|-----------------|------------------|--------|
| `muninn-android` | Kotlin | Android (PoA/Mobile) | CSLB, mTLS, EMV/NFC, Play Integrity | Final |
| `muninn-ios` | Swift | iOS (Mobile) | CSLB, mTLS, App Attest | Final |
| `muninn-pos-cpp` | C++17 | Linux Embarcado (PoA) | High performance para terminais legacy | Final |
| `muninn-node` | TypeScript | Backend (Node.js) | Integrações E-commerce Server-to-Server | Final |
| `muninn-go` | Go | Backend (Go) | SDKs internos e parceiros Go | Final |

### 2.1 Muninn Runtime

**Interface Pública e Ciclo de Vida.** Ponto único de contato (`MuninnClient`). Gerencia inicialização, thread pool e estado global do SDK. Abstrai complexidade interna oferecendo API simples e thread-safe.

### 2.2 Muninn Router

**Motor CSLB (Client-Side Load Balancing).** Mantém mapa de topologia em memória, seleciona melhor Cell (Home vs Spares). Aplica estratégias de Retry, Jitter e Failover. Elimina gargalo de Load Balancers centrais, reduzindo latência.

### 2.3 Muninn Security

**Gestor de Identidade e Criptografia.** Gerencia par de chaves (Secure Enclave), realiza handshake mTLS com Yggdrasil Sidecar (Backend). Valida assinaturas digitais do Heimdall. Garante zero trust na borda.

### 2.4 Muninn Journal

**Persistência, Idempotência e Verificação.** Garante ID único (`idempotency_key` UUID v4) e armazena **Recibos Criptográficos (Merkle Proofs)**. Permite cliente **provar** pagamento mesmo se Stamp original desaparecer. Store & Forward para offline.

## 3. Fluxos Dinâmicos

### 3.1 Descoberta de Topologia (Heimdall → Mapa Assinado)

```mermaid
sequenceDiagram
    participant SDK as "Muninn SDK"
    participant CDN as "Heimdall (CDN)"
    participant UBC as "UBC-01 (Home)"

    SDK->>CDN: GET /topology/M123.json (Cache-first)
    CDN-->>SDK: 200 OK (Signed Map, TTL 60s)
    SDK->>SDK: Valida Assinatura (Pub Key Heimdall)
    SDK->>SDK: Select Home Cell → UBC-01
    SDK->>UBC: POST /authorize (mTLS) com Payload Assinado
    UBC-->>SDK: 200 OK (Approved + Merkle Proof)
```

**Algoritmo CSLB:**
1. **Validação:** Verificar `integrity.signature` (ECDSA P-256). Se inválida → Panic Mode.
2. **Home First:** Tentar sempre `home_cell` (Sticky Session).
3. **Failover:** Em erro (Timeout/5xx), iterar sobre `spare_cells`.
4. **Failover Origin Header:** `x-failover-origin: {Home-Cell-ID}` para backend buscar dados.

### 3.2 Auto-Rotação de Certificado (< 30 dias para expiração)

```mermaid
sequenceDiagram
    participant SDK as "Muninn SDK"
    participant Enclave as "Secure Enclave"
    participant Svalinn as "Svalinn (PKI)"

    SDK->>SDK: Check expiry (daily)
    SDK->>Enclave: GenerateKeyPair(ECC P-256)
    Enclave-->>SDK: Public Key
    SDK->>Svalinn: POST /rotate (CSR + Old Cert, mTLS)
    Svalinn-->>SDK: 200 OK (New Certificate)
    SDK->>Enclave: Store New Certificate
```

**Grace Period:** 24h para disseminar novo certificado (CRL updates).

### 3.3 Merkle Proof Verification (Blind Reversal Verificado)

```mermaid
sequenceDiagram
    participant SDK as "Muninn SDK"
    participant Home as "UBC-Home (Morta)"
    participant Spare as "UBC-Spare (Viva)"
    participant Ledger as "Global Ledger"

    SDK->>Home: POST /authorize → Proof={Hash: 0xAbc, Path: [...]}
    Home-->>SDK: 200 OK (Merkle Proof)
    Note over Home: Home Dies!
    SDK->>Spare: POST /cancel (SignedProof + FailoverHeader)
    Spare->>Ledger: Verify(Proof.RootHash) in Block
    Ledger-->>Spare: Valid (Block #500)
    Spare-->>SDK: 200 OK (Estornado com Segurança)
```

**Merkle Tree Eficiente:** SDK recebe apenas siblings (~20 hashes para 1M transações), não árvore inteira.

### 3.4 Bootstrapping com Jitter (Fallback: CDN → Seed Nodes)

```mermaid
flowchart TD
    Start("Falha CDN (5xx/Timeout)") --> Jitter["Calcula Jitter (0-5s)"]
    Jitter --> Sleep["Dorme (Thread.sleep)"]
    Sleep --> SeedList["Lê Seed List (DNS Rotativo)"]
    SeedList --> TrySeed{"Tenta Seed Node"}
    TrySeed -- "Sucesso (200 OK)" --> Validate{"Assinatura Válida?"}
    TrySeed -- "Falha" --> Backoff["Backoff Exponencial (2^N)"]
    Backoff --> MaxRetry{"Max Retries?"}
    MaxRetry -- "Não" --> TrySeed
    MaxRetry -- "Sim" --> Panic["Panic Mode (Sem Rede)"]
    Validate -- "Sim" --> Success("✅ Bootstrapped")
    Validate -- "Não" --> Panic
```

**Anti-Thundering Herd:** Jitter obrigatório evita DDoS autoinfligido em falhas massivas.

## 4. Interfaces e Contratos

### 4.1 MuninnClient (Pública)

```kotlin
// Android/Kotlin
interface MuninnClient {
    suspend fun authorize(req: AuthorizeRequest): Result<AuthorizeResponse>
    suspend fun confirm(req: ConfirmRequest): Result<ConfirmResponse>
    suspend fun cancel(req: CancelRequest): Result<CancelResponse>
}

data class AuthorizeRequest(
    val merchantId: String,
    val amount: Long,              // Centavos
    val panToken: String,          // Blob opaco E2EE (DUKPT)
    val idempotencyKey: UUID       // UUID v4 do cliente
)
```

```swift
// iOS/Swift
protocol MuninnClient {
    func authorize(req: AuthorizeRequest) async throws -> AuthorizeResponse
    func confirm(req: ConfirmRequest) async throws -> ConfirmResponse
}

struct AuthorizeRequest {
    let merchantId: String
    let amount: Int64              // Centavos
    let panToken: String           // Blob opaco E2EE
    let idempotencyKey: UUID
}
```

### 4.2 AuthorizeResponse (Protobuf)

```protobuf
message AuthorizeResponse {
  enum Status { APPROVED = 0; DECLINED = 1; ERROR = 2; }

  Status status = 1;
  string authorization_code = 2;     // Ex: "123456"
  string network_response = 3;       // Ex: "Transação Aprovada"
  repeated string errors = 4;        // Erros não-bloqueantes
  map<string, string> metadata = 5;  // NSU, Data, etc.
  MerkleProof proof = 6;             // Prova de inclusão no bloco
}

message MerkleProof {
    bytes root_hash = 1;
    repeated bytes siblings = 2;     // Hashes irmãos (O(log n))
    int64 block_height = 3;
}
```

### 4.3 Topology Map Schema (JSON)

```json
{
  "meta": {
    "version": "v56",
    "ttl_seconds": 3600,
    "strategy": "sticky_primary"
  },
  "home_cell": {
    "id": "UBC-01",
    "endpoint": "https://br-south.bifrost.io",
    "weight": 100
  },
  "spare_cells": [
    {
      "id": "UBC-02",
      "endpoint": "https://br-north.bifrost.io",
      "priority": 1
    }
  ],
  "integrity": {
    "alg": "ES256",                    // ECDSA P-256
    "kid": "key-br-v1",
    "signature": "MEUCIQ...",          // Assinatura digital
    "issued_at": "2023-10-27T10:00:00Z",
    "expires_at": "2023-10-27T11:00:00Z"
  }
}
```

### 4.4 panToken (Blob Opaco E2EE)

**Envelope Criptografado** gerado no Kernel EMV/NFC do dispositivo. SDK não possui chaves para abrir. Estrutura interna:
- **Header (Público):** KSN, Encr Type, Format Version
- **Body (Criptografado - DUKPT/AES-256-GCM):** Track 2, EMV Tags (9F26, 9F27, 95, 9B, etc.), PIN Block (opcional)

**Dados Sensíveis Nunca Expostos Pelo SDK:**
- PAN completo (apenas mascarado 6+4 se cache local)
- PIN Block
- CVV/CVC
- Track Data completo
- Card Expiry (em transações)

## 5. Dependências

| Dependência | Criticidade | Relação | Mitigação |
|------------|-------------|--------|-----------|
| **Heimdall (CDN)** | Crítica | Mapa de Topologia assinado | Seed Nodes com Jitter |
| **Svalinn (PKI)** | Crítica | Emissão e renovação de certificados | Auto-rotation 30 dias antes exp. |
| **Hardware Seguro** | Crítica | Secure Enclave (chave privada P-256) | Panic Mode se indisponível |
| **Huginn (Backend)** | Crítica | Processa autorização e transação | UBC Failover (Blind Reversal) |
| **Yggdrasil Sidecar** | Crítica | mTLS Gateway (Ingress) | Failover para Spare Cell |
| **DNS Seeds** | Alta | Bootstrap fallback (GeoDNS rotativo) | Hardcoded em binário |

## 6. Timeouts e SLOs

| Parâmetro | Valor | Justificativa |
|-----------|-------|---------------|
| **CDN Connect Timeout** | 3000ms | RTT rápido em 4G/WiFi |
| **Seed Connect Timeout** | 5000ms | Seed pode estar sob carga |
| **Transaction Timeout** | 15000ms | Inclui retries + rede instável |
| **Max Retries (Failover)** | 3 | Home + 2 Spares |
| **Jitter Range** | 0-5000ms | Anti-DDoS em falhas massivas |
| **Certificate Grace Period** | 24h | Propagação CRL global |
| **SDK Init Latency P99** | < 2000ms | Boot rápido (mapa + chaves) |
| **Transaction Latency P99** | < 500ms | Experiência mobile aceitável |

## 7. Segurança na Borda (Zero Trust)

### Autenticação & Identidade
- **mTLS 1.3** com chaves ECDSA P-256 geradas em Secure Enclave (não exportáveis)
- **Certificate Rotation** automática (< 30 dias para expiração)
- **Device Attestation:** Play Integrity (Android), App Attest (iOS)
- **Panic Mode:** Bloqueia operações se Root/Jailbreak detectado ou cert inválido

### Integridade de Dados
- **Topology Map:** Assinado digitalmente (ECDSA P-256) pelo Heimdall
- **panToken:** Blob opaco E2EE (DUKPT/AES-256-GCM) do Kernel
- **Idempotency Key:** UUID v4 único por transação (Exactly-Once Delivery)
- **Merkle Proofs:** Verificação criptográfica de inclusão no bloco

### Resiliência Offline
- **Store & Forward:** Fila persistida localmente (encrypted SQLite/Room)
- **Offline Queue Sync:** Drenagem automática quando rede restaurada
- **Backup Routing:** Blind Reversal com Merkle Proof para failover

## 8. Observabilidade

### Métricas do SDK (Client-Side)
- `sdk_initialization_time_ms` (Histogram): Boot até ready
- `sdk_topology_fetch_success_rate` (Gauge): CDN vs Seed hit ratio
- `sdk_transaction_latency_ms` (Histogram): Latência percebia (authorize → resposta)
- `sdk_security_violation_count` (Counter): Root/Jailbreak/Cert inválido
- `sdk_offline_queue_size` (Gauge): Transações pendentes

### Logs Seguros
- JSON estruturado em produção
- **NUNCA:** PAN completo, PIN, CVV, Track Data, credenciais
- **SIM:** MTI, STAN, Status, RC, merchant_id (mascarado)
- Correlação automática: trace_id + span_id

### SLOs
| Métrica | SLI | Target | Ação |
|---------|-----|--------|------|
| `sdk_initialization_time_ms` | P99 | < 2000ms | Investigar CDN + payload |
| `sdk_topology_fetch_success_rate` | Taxa | > 99.5% | Ativar Seed, investigar CDN |
| `sdk_transaction_error_rate` | Taxa | < 0.1% | Debug conectividade |

## 9. Ciclo de Vida e Governança

### Onboarding (Primeiro Uso)
1. Lojista digita `ActivationCode` (via e-mail/SMS)
2. SDK gera par P-256 no Secure Enclave
3. SDK cria CSR e envia para Svalinn
4. Svalinn valida com Keycloak/Vanir, emite X.509
5. SDK persiste certificado + chave (nunca exportável)

### Atualização de CRL (Lista de Revogação)
- Baixa de Heimdall a cada 24h
- Cache local para boot rápido
- Fallback: usar CRL anterior se download falhar

### Versionamento Semântico
- **Major:** Quebra de API pública (ex: assinatura `authorize()`)
- **Minor:** Novas funcionalidades compatíveis (ex: suporte PIX)
- **Patch:** Bug fixes + atualizações de certificado

### Suporte & EOL
- **Suporte ativo:** N-2 (Current, Previous, Legacy)
- **End-of-Life:** Versões antigas podem ser bloqueadas por Heimdall

---

## Referência

**ADRs Aplicáveis:**
- ADR-SDK-001: Thin Client (zero lógica de negócio)
- ADR-SDK-002: Client-Side Load Balancing (CSLB)
- ADR-SDK-003: Zero Trust na Borda (mTLS obrigatório)
- ADR-SDK-004: Map Integrity (assinatura digital)
- ADR-SDK-006: Seed Nodes (bootstrapping resiliente)
- ADR-SDK-008: Idempotency Key (UUID v4)

**Compatibilidade Certificada:**
- Heimdall 3.0.0 (topology + CRL)
- Svalinn 3.0.0 (certificate issuance)
- Huginn 3.0.0 (transaction processing)
