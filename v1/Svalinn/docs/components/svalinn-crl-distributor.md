---
id: svalinn-crl-distributor
title: Svalinn CRL Distributor (The Town Crier)
type: Component-Architecture
version: 2.3.0
compatibility: ["svalinn-v2.3", "heimdall-v2"]
tech_stack: ["Java 21", "Quarkus 3.x", "MinIO (S3)", "HashiCorp Vault"]
domain: Security-Core
owners: ["Bifrost Security Team"]
status: Draft
---

**Tipo:** Componente (Worker)
**Responsabilidade:** Worker que periodicamente compila a lista de certificados
revogados (CRL) a partir do Vault/DB e publica de forma estática no Storage
Global (Origin).

---

## 1. Visão Geral

O **Svalinn CRL Distributor** garante que a informação de revogação chegue à
borda. Enquanto o Svalinn API revoga logicamente, o Distributor materializa essa
decisão, garantindo que Sidecars e SDKs parem de confiar em certificados
comprometidos.

> **Filosofia:** "Eventual Consistency, Strong Security."
> A revogação não precisa ser atômica globalmente, mas deve ser propagada com
> previsibilidade (ex: < 15min) para todos os pontos da rede.

### 1.1 Responsabilidades

1. **CRL Generation:**

   - Conecta periodicamente ao Vault para extrair a lista oficial de Serial
     Numbers revogados.
   - Assina a lista (formato X.509 CRL v2) usando a chave da CA Intermediária
     (via Vault Agent).

2. **CRL Publication (Origin Push):**

   - Faz upload do arquivo `crl.pem` (e opcionalmente `crl.der`) para o MinIO
     Global no Stamp‑MGMT.
   - Atualiza o arquivo de metadata (`version.json`) para controle de cache.

3. **Cache Purge:**
   - Se configurado, invalida o cache da CDN (CloudFront/Akamai) para forçar a
     propagação imediata em casos críticos.

---

## 2. Arquitetura

```mermaid
C4Container
    title Arquitetura Svalinn CRL Distributor (Worker)

    Container_Boundary(worker_boundary, "CRL Distributor Worker") {
        Container(generator, "CRL Generator", "Go", "Gera arquivo assinado")
        Container(publisher, "S3 Publisher", "Go AWS SDK", "Upload para MinIO")
    }

    System_Ext(vault, "HashiCorp Vault", "Signer")
    System_Ext(sidecar, "Yggdrasil Sidecar", "Revocation Reader")
    System_Ext(minio, "MinIO Global", "Origin Storage")
    System_Ext(heimdall, "Heimdall", "Serve a CRL")

    Rel(generator, sidecar, "1. Fetch Revoked List", "gRPC")
    Rel(generator, vault, "2. Sign CRL", "Transit Engine")
    Rel(generator, publisher, "3. Pass File")
    Rel(publisher, minio, "4. PutObject (crl.pem)", "S3 API")
    Rel(heimdall, minio, "5. Serve", "HTTP")
```

## 3. Fluxo de Publicação (Cron Loop)

O Worker roda, por padrão, a cada **15 minutos**.

1. **Wake Up:** Cronjob dispara o job.
2. **Fetch:** Busca lista de revogados no Vault por região (ex:
   `pki_us_east_1/crl`, `pki_sa_east_1/crl`).
3. **Sign:** Solicita ao Vault a assinatura do binário da CRL regional.
4. **Upload:**
   - Bucket: `svalinn-global-crl`
   - Key: `crl/{region}/crl.pem`
   - Headers: `Cache-Control: max-age=900` (15 min)
5. **Sleep:** Encerra execução.

---

## 4. Observabilidade

| Métrica                              | Tipo        | Descrição                                                                             |
| :----------------------------------- | :---------- | :------------------------------------------------------------------------------------ |
| `svalinn_crl_gen_duration_seconds`   | Gauge       | Tempo gasto para gerar e assinar a CRL.                                               |
| `svalinn_crl_revoked_count`          | Gauge       | Número total de certificados na CRL publicada. Importante para monitorar crescimento. |
| `svalinn_crl_publish_success`        | Gauge (0/1) | Status do último upload. 1 = Success.                                                 |
| `svalinn_crl_last_publish_timestamp` | Gauge       | Timestamp Unix da última publicação com sucesso. Alerta se `now - last > 30min`.      |

---

## 5. Dependências

| Componente          | Criticidade | Impacto da Falha                                                                                       |
| :------------------ | :---------- | :----------------------------------------------------------------------------------------------------- |
| **HashiCorp Vault** | BLOQUEANTE  | Não consegue ler revogados nem assinar a CRL. A CRL antiga continua válida até expirar (`NextUpdate`). |
| **MinIO Global**    | ALTA        | Não consegue atualizar a CRL pública. Sidecars ficarão com dados estaleiros.                           |
