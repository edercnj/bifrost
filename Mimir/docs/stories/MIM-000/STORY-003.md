# MIM-000 / STORY-003: Parameter Load (SDK Download & Distribution)

**Epic:** MIM-000 — Fundação Mimir
**Status:** Draft
**Priority:** P1
**Blocked By:** STORY-001, STORY-002
**Author:** Bifrost Payments Team

---

## Objetivo

Implementar o sistema de **Parameter Load** — distribuição de tabelas de configuração (AIDs, CAPKs, BINs) para terminais POS/TEF/SmartPOS via **download assinado** com suporte a:
- **Versionamento** (cada package tem version_id)
- **Delta Updates** (apenas mudanças desde última versão)
- **Signing** (RULE-MIM-04: assinado por Svalinn PKI)
- **Compression** (ZIP/gzip para minimizar bandwidth)

---

## Contexto

Terminais em campo precisam manter suas tabelas EMV atualizadas. Em vez de atualizar via TMS (Terminal Management System) legado, o Mimir publica **Parameter Packages** que terminais baixam via:
- **gRPC** (terminais modernos): streaming binário eficiente
- **HTTP REST** (legacy POS): ZIP file download
- **SFTP** (batch via TMS)

Cada package inclui:
1. **AID Registry** (AIDs + TACs)
2. **CAPK List** (certificados públicos)
3. **BIN Database** (opcional, para RFU)
4. **Version Manifest** (metadados)
5. **Signature** (HMAC-SHA256 by Svalinn)

---

## Especificação

### 1. Package Structure

```
parameter-package-v2026021701.zip
├── manifest.json               # Package metadata
├── aids-registry.bin           # AIDs in binary format (gRPC protobuf)
├── capks.bin                   # CAPKs in binary format
├── bins-optional.bin           # BINs (optional, large file)
├── signature.txt               # HMAC-SHA256 hex (signed by Svalinn)
└── cert-chain.pem              # Public cert chain for verification
```

### 2. Manifest Structure (JSON)

```json
{
  "packageId": "param-2026021701",
  "versionId": "2026.02.17.01",
  "createdAt": "2026-02-17T10:00:00Z",
  "effectiveAt": "2026-02-17T12:00:00Z",

  "contents": {
    "aids": {
      "count": 150,
      "hashSha256": "abc123def456..."
    },
    "capks": {
      "count": 45,
      "hashSha256": "xyz789uvw012..."
    },
    "bins": {
      "count": 10000000,
      "hashSha256": "pqr345stu678...",
      "optional": true
    }
  },

  "previousVersionId": "2026.02.17.00",
  "isDeltaUpdate": true,
  "deltaChanges": {
    "aidsAdded": ["A0000000031010"],
    "aidsRemoved": [],
    "aidsModified": ["A0000000041010"],
    "capksRotated": ["K3-VISA-01"]
  },

  "signing": {
    "algorithm": "HMAC-SHA256",
    "signerCert": "svalinn://cert-mimir-2026",
    "signature": "abc123def456..."
  },

  "rolloutStrategy": {
    "canary": { "percent": 1, "terminalsCount": 100 },
    "staged": [
      { "percent": 10, "startTime": "2026-02-18T00:00:00Z" },
      { "percent": 50, "startTime": "2026-02-18T12:00:00Z" },
      { "percent": 100, "startTime": "2026-02-19T00:00:00Z" }
    ]
  }
}
```

### 3. Database Schema

```sql
CREATE TABLE simulator.parameter_packages (
    id BIGSERIAL PRIMARY KEY,

    -- Identification
    package_id VARCHAR(100) NOT NULL UNIQUE,
    version_id VARCHAR(50) NOT NULL UNIQUE,

    -- Contents
    aids_count INTEGER NOT NULL,
    capks_count INTEGER NOT NULL,
    bins_count INTEGER NOT NULL DEFAULT 0,
    bins_optional BOOLEAN NOT NULL DEFAULT true,

    -- Hashing
    manifest_hash_sha256 VARCHAR(64) NOT NULL,
    package_hash_sha256 VARCHAR(64) NOT NULL,

    -- Signing
    signing_cert_id VARCHAR(100),  -- From Svalinn
    signature_hex VARCHAR(128) NOT NULL,

    -- Versioning
    previous_version_id VARCHAR(50),
    is_delta_update BOOLEAN NOT NULL DEFAULT false,
    delta_changes JSONB,

    -- Rollout
    rollout_strategy JSONB NOT NULL,
    current_rollout_percent INTEGER NOT NULL DEFAULT 0,
    rollout_stage VARCHAR(50),

    -- Lifecycle
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    published_at TIMESTAMP WITH TIME ZONE,
    effective_at TIMESTAMP WITH TIME ZONE NOT NULL,
    deprecated_at TIMESTAMP WITH TIME ZONE,

    status VARCHAR(30) NOT NULL DEFAULT 'DRAFT',  -- DRAFT, TESTING, PUBLISHED, ROLLOUT, DEPRECATED

    created_by VARCHAR(100) NOT NULL,
    published_by VARCHAR(100),

    -- Storage
    s3_uri VARCHAR(500),  -- Optional: S3 storage
    compressed_size_bytes BIGINT,
    uncompressed_size_bytes BIGINT
);

CREATE INDEX idx_param_version ON simulator.parameter_packages (version_id);
CREATE INDEX idx_param_status ON simulator.parameter_packages (status, published_at DESC);
CREATE INDEX idx_param_effective ON simulator.parameter_packages (effective_at);
```

### 4. REST API Endpoints

#### GET /api/v1/mimir/parameter-packages/latest
Obter última versão publicada

**Response (200 OK):**
```json
{
  "packageId": "param-2026021701",
  "versionId": "2026.02.17.01",
  "createdAt": "2026-02-17T10:00:00Z",
  "effectiveAt": "2026-02-17T12:00:00Z",
  "status": "PUBLISHED",
  "downloadUrl": "https://mimir.bifrost.io/download/param-2026021701.zip",
  "isDeltaUpdate": true,
  "previousVersionId": "2026.02.17.00"
}
```

#### GET /api/v1/mimir/parameter-packages/{packageId}/download
Fazer download de package (ZIP assinado)

**Response (200 OK):**
```
Content-Type: application/zip
Content-Length: 25485476
Content-Disposition: attachment; filename="param-2026021701.zip"

[Binary ZIP data com manifest + AIDs + CAPKs + signature]
```

#### POST /api/v1/mimir/parameter-packages
Criar novo package (admin only)

**Request:**
```json
{
  "aidsToInclude": ["*"],  // "*" = all active AIDs
  "capksToInclude": ["*"],
  "binsToInclude": true,
  "isDelta": true,
  "description": "Q1 2026 update - Visa new CAPKs"
}
```

**Response (201 Created):**
```json
{
  "id": 1,
  "packageId": "param-2026021702",
  "versionId": "2026.02.17.02",
  "status": "DRAFT"
}
```

#### PUT /api/v1/mimir/parameter-packages/{id}/publish
Publicar package e iniciar rollout

**Request:**
```json
{
  "effectiveAt": "2026-02-18T00:00:00Z",
  "rolloutStrategy": {
    "canary": 1,
    "scaling": [
      { "percent": 10, "delayHours": 24 },
      { "percent": 50, "delayHours": 48 },
      { "percent": 100, "delayHours": 72 }
    ]
  }
}
```

**Response (200 OK):**
```json
{
  "packageId": "param-2026021702",
  "status": "PUBLISHED",
  "publishedAt": "2026-02-17T15:30:00Z",
  "rolloutStartsAt": "2026-02-18T00:00:00Z"
}
```

### 5. gRPC Endpoints

```protobuf
service ParameterLoadService {
    rpc GetLatestPackage(GetLatestPackageRequest) returns (ParameterPackage);
    rpc GetPackageByVersion(GetPackageByVersionRequest) returns (ParameterPackage);
    rpc DownloadPackageStream(DownloadPackageRequest) returns (stream ParameterPackageChunk);
    rpc PublishPackage(PublishPackageRequest) returns (PublishPackageResponse);
    rpc GetRolloutStatus(GetRolloutStatusRequest) returns (RolloutStatusResponse);
}

message ParameterPackage {
    string package_id = 1;
    string version_id = 2;
    string status = 3;
    google.protobuf.Timestamp published_at = 4;
    google.protobuf.Timestamp effective_at = 5;
    bytes manifest_json = 6;
    string signature_hex = 7;
}

message ParameterPackageChunk {
    bytes data = 1;
    int64 offset = 2;
    int64 total_size = 3;
}
```

---

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: Parameter Load & Distribution

  Scenario: Criar e publicar parameter package
    Given 150 AIDs ativas, 45 CAPKs ativas
    When envio POST /api/v1/mimir/parameter-packages com aidsToInclude=["*"]
    Then package criado com status=DRAFT
    And manifest.json gerado com counts corretos

    When envio PUT /api/v1/mimir/parameter-packages/{id}/publish
    Then resposta é 200 OK
    And status muda para PUBLISHED
    And signature gerada e salva
    And manifest é assinado por Svalinn PKI

  Scenario: Delta update detecta mudanças
    Given last published version é "2026.02.17.00"
    And 3 AIDs foram adicionadas desde então
    And 2 AIDs foram modificadas
    When envio POST com isDelta=true
    Then package.isDeltaUpdate = true
    And package.deltaChanges.aidsAdded contém 3 AIDs
    And package.deltaChanges.aidsModified contém 2 AIDs

  Scenario: Package download é comprimido e assinado
    Given package "param-2026021701" publicado
    When terminal solicita GET /api/v1/mimir/parameter-packages/param-2026021701/download
    Then resposta é ZIP assinado
    And ZIP contém:
      | manifest.json |
      | aids-registry.bin |
      | capks.bin |
      | signature.txt |
      | cert-chain.pem |
    And file size < 50MB

  Scenario: Staged rollout para 1% canary
    Given package com rolloutStrategy.canary=1%
    When publish com effectiveAt="2026-02-18"
    Then atual_rollout_percent = 1
    E ~100 terminais elegíveis recebem nova versão
    E após 24h sem errors > 0.1%, auto-advance para 10%

  Scenario: Terminal rejeita package com assinatura inválida
    Given terminal downloading parameter-package-v2026021701.zip
    When terminal extrai cert-chain.pem e verifica signature
    And signature NÃO corresponde a manifest.json
    Then terminal rejeita download
    And envia erro para Mimir: "signature_verification_failed"
    And não aplica nenhuma mudança

  Scenario: Delta package pode reduzir tamanho
    Given full package anterior = 50MB
    When delta package com 5 AIDs modified = 500KB
    Then tamanho economizado = 98%
    And terminais economizam bandwidth
```

---

## Sub-tarefas

- [ ] **TASK-001:** Implementar Flyway migration (V3__parameter_packages.sql)
- [ ] **TASK-002:** Implementar ParameterPackageEntity + Mapper
- [ ] **TASK-003:** Implementar PackageBuilder (gera AIDs + CAPKs + BINs binários)
- [ ] **TASK-004:** Integração com Svalinn para signing (HMAC-SHA256)
- [ ] **TASK-005:** Implementar ZIP compression + manifest.json
- [ ] **TASK-006:** REST endpoints (GET latest, GET download, POST create, PUT publish)
- [ ] **TASK-007:** gRPC endpoints (DownloadPackageStream)
- [ ] **TASK-008:** Delta update detection (compare AIDs)
- [ ] **TASK-009:** Staged rollout orchestration (auto-advance)
- [ ] **TASK-010:** OpenTelemetry metrics (download count, rollout progress)
- [ ] **TASK-011:** Testes (signature verification, compression, delta detection)

---

## Métricas

| Métrica | Tipo | Descrição |
|---------|------|-----------|
| `mimir.package.downloads.total` | Counter | Total downloads por version |
| `mimir.package.rollout.percent` | Gauge | Current rollout % por package |
| `mimir.package.download.size` | Histogram | Compressed size em bytes |
| `mimir.package.signature.failures` | Counter | Signature verification failures |

---

## Referências

- [STORY-001 (EMV Tables)](./STORY-001.md)
- [STORY-002 (BIN Service)](./STORY-002.md)
- [STORY-005 (CAPK Security)](./STORY-005.md)
- [MIM-000 Epic](./MIM-000.md)
