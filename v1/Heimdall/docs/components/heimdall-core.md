---
id: heimdall-core
title: Heimdall Core (Publisher)
type: Component-Architecture
version: 3.0.0
compatibility: ["heimdall-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "MinIO SDK", "Bouncy Castle (ECDSA)"]
domain: Discovery-Core
owners: ["Bifrost Platform Team"]
status: Final
---

# Heimdall Core (Publisher)

**Heimdall Core** é o mecanismo de trabalho (Publisher) responsável pela geração
imutável de Mapas de Topologia. Ele transforma eventos dinâmicos de
infraestrutura (do Brokkr/Vanir) em artefatos estáticos, criptograficamente
verificáveis, servidos via CDN.

## 1. Arquitetura Interna

O Publisher opera como um processador de fluxo reativo, consumindo eventos e
produzindo arquivos.

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Heimdall_Publisher ["Heimdall Publisher (Quarkus)"]
        EventBus[RabbitMQ Consumer]

        subgraph Logic
            MapBuilder[Map Builder Engine]
            Signer["Signer Service (ECDSA)"]
            Compressor[GZIP Compressor]
        end

        subgraph Storage
            MinIOClient[MinIO Client]
            MetaDBClient["Metadata DB (Yugabyte)"]
        end

        EventBus --> MapBuilder
        MapBuilder --> MetaDBClient
        MapBuilder --> Signer
        Signer --> Compressor
        Compressor --> MinIOClient
    end
```

### 1.2 Modelo de Concorrência

- **Mensageria Reativa**: Usa SmallRye/Mutiny para consumo não-bloqueante de
  eventos.
- **Virtual Threads**: Java 21 Virtual Threads para I/O bloqueante
  (Database/MinIO) dentro do pipeline reativo.

---

## 2. Lógica de Geração de Mapa

### 2.1 Algoritmo: `BuildTopology(MerchantID)`

1. **Busca Contexto**: Consulta `Vanir` para o `HomeStamp` e `FailoverStamps` do
   Merchant.
2. **Resolve Endpoints**: Consulta `Yggdrasil Topology Store` para Células
   ativas nesses Stamps.
3. **Filtra Saudáveis**: Remove Células marcadas como `Unhealthy` ou `Draining`.
4. **Monta JSON**: Constrói o payload.
5. **Assina**: Calcula Hash -> Assina com Chave da Região.
6. **Publica**: Upload para MinIO + Purge CDN.

### 2.2 Layout de Armazenamento (MinIO)

A estrutura é otimizada para serviço HTTP de alto throughput.

`s3://topology-bucket/v1/{region}/{shard_id}/{merchant_id}.json`

- **Region**: Geo-particionamento (ex: `us-east-1`).
- **Shard ID**: `Hash(MerchantID) % 100` para evitar gargalos de listagem de
  diretório.
- **Metadados do Objeto**:
  - `Content-Type`: `application/json`
  - `Content-Encoding`: `gzip`
  - `Cache-Control`: `public, max-age=60`
  - `x-amz-meta-signature-kid`: ID da chave utilizada.

---

## 3. Segurança (Assinatura)

### 3.1 Implementação ECDSA

Heimdall usa o utilitário de criptografia `bifrost-common`.

- **Algoritmo**: `ES256` (ECDSA usando P-256 e SHA-256).
- **Armazenamento de Chaves**: Chaves são armazenadas no HashiCorp Vault
  (Transit Engine). O Publisher **não** tem acesso às chaves privadas; ele envia
  o hash para o Vault e recebe a assinatura.

```java
// Logic snippet
public Signature sign(byte[] payload, String region) {
    byte[] digest = MessageDigest.getInstance("SHA-256").digest(payload);
    String keyName = "heimdall-signing-" + region;
    return vaultClient.sign(keyName, digest);
}
```

---

## 4. Configuração

| Variável             | Tipo     | Padrão             | Descrição                    |
| :------------------- | :------- | :----------------- | :--------------------------- |
| `MINIO_ENDPOINT`     | URL      | -                  | Endereço interno do MinIO    |
| `MINIO_BUCKET`       | String   | `bifrost-topology` | Bucket alvo                  |
| `CDN_PURGE_URL`      | URL      | -                  | Endpoint para purge de cache |
| `SIGNING_KEY_PREFIX` | String   | `heimdall-key-`    | Prefixo para chaves do Vault |
| `PUBLISH_TIMEOUT`    | Duration | `5s`               | Tempo máx para gerar mapa    |

---

## 5. Observabilidade

### 5.1 Métricas

| Nome da Métrica                   | Tipo      | Descrição                        |
| :-------------------------------- | :-------- | :------------------------------- |
| `heimdall_map_generation_seconds` | Histogram | Tempo para build + sign + upload |
| `heimdall_published_bytes_total`  | Counter   | Volume de dados enviado ao MinIO |
| `heimdall_signing_errors`         | Counter   | Falhas na interação com Vault    |

### 5.2 Alertas

- **Alta Latência**: Se P99 generation > 5s.
- **Mapas Obsoletos**: Se um evento `HomeAssigned` não resultar em novo arquivo
  em 30s.
