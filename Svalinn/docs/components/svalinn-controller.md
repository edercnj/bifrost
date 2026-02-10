---
id: svalinn-controller
title: Svalinn Controller (CRL Distributor)
type: Component-Architecture
version: 3.0.0
compatibility: ["svalinn-v3.0"]
tech_stack: ["Java 21", "Quartz", "MinIO"]
domain: Security-Controller
owners: ["Bifrost Security Team"]
status: Final
---

# Svalinn Controller (CRL Distributor)

**Svalinn Controller** é responsável por garantir que a "Lista Negra" (CRL) esteja atualizada e distribuída globalmente. Ele também age como auditor de expiração.

## 1. Arquitetura Interna

### 1.1 Visão Modular

```mermaid
graph TD
    subgraph Svalinn_Ctl ["Svalinn Controller"]
        Generator[CRL Generator]
        Janitor[Expired Cert Janitor]
        Distributor[S3 Distributor]

        Generator -- "Consulta Revogados" --> DB[(Yggdrasil DB)]
        Generator -- "Assina CRL" --> Core[Svalinn Core]

        Core -- "Arquivo Assinado" --> Distributor
        Distributor -- "Upload" --> CDN[MinIO/CloudFront]
    end
```

---

## 2. Lógica & Processos

### 2.1 Loop de Geração CRL

Roda a cada 10 minutos ou via Trigger de Evento.

1.  **Snapshot**: Busca todos `serial_number` com status `REVOKED` no banco `svalinn`.
2.  **Format**: Cria estrutura X.509 v2 CRL.
3.  **Sign**: Solicita assinatura da CA (Svalinn Core).
4.  **Publish**: Salva em `s3://pki/crl/master.crl`.

### 2.2 Auditoria de Expiração

Roda diariamente.

1.  Busca certificados expirados (`expires_at < NOW`).
2.  Marca status como `EXPIRED` (para analytics).
3.  Emite alerta se certificados de infraestrutura crítica (ex: Sindri Root) estiverem para expirar em < 30 dias.

---

## 3. Configuração

| Variável       | Tipo     | Padrão | Descrição                 |
| :------------- | :------- | :----- | :------------------------ |
| `CRL_INTERVAL` | Duration | `10m`  | Frequência de atualização |
| `CRL_BUCKET`   | String   | `pki`  | Bucket de distribuição    |

---

## 4. Observabilidade

| Nome da Métrica           | Tipo  | Descrição         |
| :------------------------ | :---- | :---------------- |
| `svalinn_crl_size_bytes`  | Gauge | Tamanho da lista  |
| `svalinn_crl_lag_seconds` | Gauge | Atraso na geração |
