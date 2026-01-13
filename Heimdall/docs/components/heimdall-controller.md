---
id: heimdall-controller
title: Heimdall Controller (Fallback Seed)
type: Component-Architecture
version: 3.0.0
compatibility: ["heimdall-v3.0"]
tech_stack: ["Go 1.22", "DNS (CoreDNS Plugin)"]
domain: Discovery-Controller
owners: ["Bifrost Mobile Team"]
status: Final
---

# Heimdall Controller (Fallback Seed)

**Heimdall Controller**, neste contexto, atua como o **Seed Server** e Autoridade de Fallback. Embora a maioria dos clientes use o CDN, em uma falha catastrófica de CDN, este componente serve como a fonte de verdade de último recurso.

## 1. Arquitetura Interna

Ele é um servidor HTTP/DNS leve, altamente cacheado.

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Seed_Server ["Heimdall Seed (Go)"]
        SyncAgent[Sync Agent]
        GeoDNS[GeoIP DNS Logic]
        StaticServ[Static File Server]

        SyncAgent -- "Pull" --> MinIO[MinIO Bucket]
        SyncAgent -- "Cache" --> LocalDisk[Local SSD]

        GeoDNS -- "Resolve" --> LocalDisk
        StaticServ -- "Serve" --> LocalDisk
    end
```

### 1.2 Lógica & Comportamento

1.  **Sync Loop**: A cada 1 minuto, baixa o mapa `global-seed.json` mais recente do MinIO.
2.  **DNS Rescue**: Se o cliente tentar resolver `seed.bifrost.io`, o GeoDNS retorna o IP do Stamp saudável mais próximo baseado no IP de origem (GeoIP).
3.  **Bootstrapping**: Quando o App é instalado pela primeira vez, ele não sabe "quem" é o Bifrost. Ele consulta `https://seed.bifrost.io/bootstrap` servido por este componente.

---

## 2. Interfaces

### 2.1 API Pública (Internet Facing)

Apenas endpoints públicos seguros e estáticos.

**GET /bootstrap**
Retorna a lista de CDNs raiz.

```json
{
  "cdns": ["https://cdn1.bifrost.net", "https://cdn2.bifrost.com"],
  "min_version": "3.0.0"
}
```

---

## 3. Configuração

| Variável        | Tipo     | Padrão  | Descrição                 |
| :-------------- | :------- | :------ | :------------------------ |
| `SYNC_INTERVAL` | Duration | `60s`   | Frequência de atualização |
| `GEOIP_DB_PATH` | Path     | `/data` | Caminho do BD MaxMind     |

---

## 4. Observabilidade

| Nome da Métrica                | Tipo    | Descrição                      |
| :----------------------------- | :------ | :----------------------------- |
| `heimdall_seed_requests_total` | Counter | Total de bootstraps realizados |
| `heimdall_seed_sync_errors`    | Counter | Erros ao baixar do MinIO       |
| `heimdall_geoip_lookups`       | Counter | Resoluções DNS                 |
