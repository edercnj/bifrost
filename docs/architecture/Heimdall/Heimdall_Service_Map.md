# 👁️ Heimdall — Mapa de Serviços, Operadores e Componentes

## 1. Visão Geral

O **Heimdall** é o serviço de **Discovery e Topologia** da plataforma. Ele não está no caminho crítico da transação (Data Plane), mas é vital para o roteamento correto e balanceamento de carga no cliente (CSLB). Sua arquitetura é baseada em **Publicação Estática** (CDN First) e **Integridade Criptográfica**.

Este mapa detalha os componentes de backend (Control Plane) e infraestrutura de distribuição.

---

## 2. Serviços e Sidecars a serem criados

| Nome Técnico Sugerido  | Tipo                     | Stack      | Responsabilidade                                                                                               | Origem             | Observações                                                          |
| :--------------------- | :----------------------- | :--------- | :------------------------------------------------------------------------------------------------------------- | :----------------- | :------------------------------------------------------------------- |
| `heimdall-publisher`   | **Worker** (Deployment)  | Go 1.21+   | Escuta eventos do Brokkr (via fila ou stream), consolida o estado das UBCs, assina o JSON e publica no S3/CDN. | `ADR-03`           | Componente central do Control Plane. Não expõe API pública.          |
| `heimdall-api`         | **Service** (Deployment) | Go 1.21+   | API de Gestão (Backoffice) para forçar rebuild de mapas, rotação de chaves e consulta de status.               | `ADR-10`           | Usado pela CLI `bifrost-cli` e dashboards de operação.               |
| `heimdall-seed-server` | **Service** (Deployment) | Nginx / Go | Servidor HTTP simples e leve que serve o arquivo de topologia estático em caso de falha da CDN.                | `ADR-02`, `ADR-07` | Deployado em cada região (Stamp) atrás de um Load Balancer regional. |

---

## 3. Operadores, CRDs e Infra Declarativa

_O Heimdall reage a CRDs do Brokkr, mas não possui operadores próprios._

---

## 4. Databases, Schemas e Storage

| Nome Lógico        | Tipo               | Engine                | Papel                                                                            | Origem             | Observações                                          |
| :----------------- | :----------------- | :-------------------- | :------------------------------------------------------------------------------- | :----------------- | :--------------------------------------------------- |
| `topology-bucket`  | **Object Storage** | S3 / GCS / Azure Blob | Armazena os arquivos JSON de topologia (`{merchant_id}.json`) versionados.       | `ADR-02`, `ADR-04` | Origem para a CDN. Deve ter versionamento ativado.   |
| `heimdall-meta-db` | **Database**       | YugabyteDB (Global)   | Armazena metadados de chaves de assinatura (Keyring) e histórico de publicações. | `ADR-09`           | Acessa o mesmo cluster global do Yggdrasil (Tier 2). |

> Dev/CI: buckets S3 simulados via **LocalStack** conforme [ADR-BIFROST-23](../Bifrost/ADR/ADR-BIFROST-23.md). CDN pode ser mock/noop local.

---

## 5. Tópicos, Filas e Event Streams

| Tópico / Subject          | Tipo       | Sistema  | Produtores           | Consumidores         | Origem   |
| :------------------------ | :--------- | :------- | :------------------- | :------------------- | :------- |
| `brokkr.cell.events`      | **Stream** | RabbitMQ | `brokkr-controller`  | `heimdall-publisher` | `ADR-03` |
| `heimdall.publish.events` | **Event**  | RabbitMQ | `heimdall-publisher` | Audit / Ops          | `ADR-03` |

---

## 6. SDKs e Bibliotecas Internas

| Nome da Lib             | Linguagem            | Propósito                                                                                 | Origem   |
| :---------------------- | :------------------- | :---------------------------------------------------------------------------------------- | :------- |
| `heimdall-signer-lib`   | Go                   | Lib compartilhada para assinar payloads JSON (usada pelo Publisher e CLI).                | `ADR-05` |
| `heimdall-verifier-lib` | C++ / Kotlin / Swift | Lib cliente para verificar assinaturas e validar integridade do mapa (usada pelo Muninn). | `ADR-05` |

---

## 7. Infraestrutura de Suporte (Dependencies)

| Componente         | Tipo    | Papel                   | Origem                                                                           | Observações |
| :----------------- | :------ | :---------------------- | :------------------------------------------------------------------------------- | :---------- | ------------------------------------------------------- |
| `cdn.bifrost.io`   | **CDN** | Cloudflare / CloudFront | Cache global dos arquivos JSON. Deve respeitar headers `ETag` e `Cache-Control`. | `ADR-02`    |
| `kms-signing-keys` | **KMS** | AWS KMS / Vault         | Armazena as chaves privadas regionais usadas para assinar os mapas.              | `ADR-09`    | Apenas o `heimdall-publisher` tem acesso de uso (sign). |

---

## 8. Diagramas Necessários

### Fluxo de Publicação (Publisher)

```mermaid
flowchart LR
    Brokkr["brokkr-controller (CellUp)"]
    Vanir["vanir (HomeAssigned)"]
    Publisher["heimdall-publisher"]
    KMS["KMS/Vault"]
    S3["topology-bucket"]
    CDN["cdn.bifrost.io"]

    Brokkr -- "CellUp Event" --> Publisher
    Vanir -- "Placement" --> Publisher
    Publisher -- "Hash + Sign" --> KMS
    KMS -- "Signature" --> Publisher
    Publisher -- "Upload JSON" --> S3
    Publisher -- "Purge" --> CDN
```

### Fluxo de Consumo (SDK)

```mermaid
sequenceDiagram
    autonumber
    participant SDK as "Muninn SDK"
    participant Cache as "Cache Local"
    participant CDN as "CDN"
    participant Seed as "Seed Server"

    SDK->>Cache: Ler topology-cache
    alt Cache Hit
        Cache-->>SDK: Map OK
    else Miss/Expirado
        SDK->>CDN: GET /topology/{merchant}.json
        alt CDN OK
            CDN-->>SDK: 200 JSON + Signature
        else CDN Fail
            SDK->>Seed: GET /topology?hint=geo
            Seed-->>SDK: 200 JSON + Signature (ou 503)
        end
        SDK->>SDK: Validate signature (Keyring)
    end
```

---

## 9. Alterações necessárias no arquivo de arquitetura

- [ ] **Formalizar o `heimdall-seed-server`:** O documento menciona "UBC expõe endpoint", mas é melhor ter um componente dedicado leve (Nginx) para não acoplar com o Huginn.
- [ ] **Detalhar o Schema do JSON:** Adicionar um exemplo completo do JSON de topologia no apêndice.
