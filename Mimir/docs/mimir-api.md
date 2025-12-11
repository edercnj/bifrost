---
id: mimir-api
title: Mimir API (Gateway)
type: Component-Architecture
version: 1.0.0
owner: Bifrost Payments Team
status: Approved
---

**Tipo:** Componente (Hybrid Gateway)
**Responsabilidade:** Expor endpoints de gestão para Engenharia de Pagamentos e endpoints de consulta otimizados para Terminais.

---

## 1. Visão Geral

O **Mimir API** possui dois perfis de consumo distintos:

1.  **Management Plane (REST):** Baixo volume, escrita crítica. Usado por engenheiros para subir chaves e configurar parâmetros.
2.  **Device Plane (Protobuf/HTTP):** Alto volume, leitura massiva. Usado por milhoões de terminais para baixar parâmetros (tabelas) na inicialização.

---

## 2. Contratos REST (Management)

Endpoints para configuração do sistema.

### 2.1 Gestão de EMV

#### **Application Identifiers (AIDs)**

`POST /v1/protocols/emv/aids`

Atualiza ou cria um AID. Payload define o comportamento do chip.

```json
{
  "aid": "A0000000031010",
  "label": "Visa Credit",
  "version": "0140",
  "tac_default": "DC4000A000",
  "tac_denial": "0010000000",
  "tac_online": "DC40049800",
  "floor_limit": 5000,
  "allow_contactless": true
}
```

#### **CA Public Keys (CAPKs)**

`POST /v1/protocols/emv/capks`

Upload de chaves públicas das bandeiras para autenticação offline (SDA/DDA).

```json
{
  "rid": "A000000003",
  "index": "F2",
  "modulus": "A1B2C3...",
  "exponent": "03",
  "expiry_date": "2030-12-31",
  "checksum": "SHA1-HASH..."
}
```

### 2.2 Gestão de BINs

`POST /v1/directory/bins/batch`

Ingestão em lote de faixas de BIN (arquivos brutos da Visa/Master).

```json
{
  "source": "VISA_GLOBAL_BIN_TABLE_V45",
  "bins": [
    {
      "start": "411111",
      "end": "411111",
      "brand": "VISA",
      "type": "CREDIT",
      "country": "US"
    },
    {
      "start": "400000",
      "end": "400010",
      "brand": "VISA",
      "type": "DEBIT",
      "country": "BR"
    }
  ]
}
```

---

## 3. Contratos Device Plane (Consulta)

Endpoints otimizados para download de parâmetros por terminais. Retornam **Protobuf** binário para economizar banda em conexões 3G/GPRS.

### 3.1 GetConfigProfile

`POST /device/v1/config/profile`

O terminal envia suas capacidades e recebe o pacote de tabelas ideal.

**Request (Protobuf):**

```protobuf
message DeviceCapabilities {
  string serial_number = 1;
  string model = 2;
  bool has_contactless = 3;
  repeated string supported_kernels = 4; // ["EMV", "NFC"]
}
```

**Response (Protobuf):**

```protobuf
message ConfigProfile {
  string profile_version = 1; // Para caching local
  repeated EmvAid aids = 2;
  repeated Capk capks = 3;
  repeated ExceptionBin bins = 4; // Apenas BINs com regras especiais
}
```

---

## 4. Arquitetura de Dados

- **Writes:** Encaminhados para RabbitMQ (`mimir.cmd.*`) para validação pelo Core.
- **Reads:** Consultados via **Yggdrasil Sidecar** (Cache L2 Global).
