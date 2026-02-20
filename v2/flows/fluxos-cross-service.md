---
parent: bifrost-platform
section: fluxos-cross-service
---

# 11. Fluxos Cross-Service

## 11.1 Fluxo de Autorização (Venda)

```mermaid
sequenceDiagram
    autonumber
    participant SDK as Muninn SDK
    participant Heimdall as Heimdall (REST API)
    participant Gateway as Cell Gateway (Ingress)
    participant Huginn as Huginn
    participant PG as PostgreSQL (Cell)
    participant DF as Dragonfly L2 (Stamp)

    Note over SDK, Heimdall: 1. Descoberta de Topologia
    SDK->>Heimdall: GET /api/v1/topology/merchants/123
    Heimdall-->>SDK: Topology Map (Home + Spare Cells, assinado ES256)
    SDK->>SDK: Valida assinatura (chave pública Svalinn)

    Note over SDK, Gateway: 2. Roteamento Client-Side
    SDK->>Gateway: POST /api/v1/authorize (mTLS, destino = Home Cell 01)

    Gateway->>Huginn: POST /api/v1/authorize

    alt Cache L1 Hit (Caffeine)
        Huginn->>Huginn: Contexto em memória (Caffeine)
    else Cache L1 Miss
        alt Cache L2 Hit (Dragonfly)
            Huginn->>DF: GET context:merchant_id:device_id
            DF-->>Huginn: Contexto
            Huginn->>Huginn: Atualiza L1
        else Cache L2 Miss
            Huginn->>PG: SELECT ... FROM merchant_context
            PG-->>Huginn: Row(s)
            Huginn->>Huginn: Atualiza L1 (Caffeine)
            Huginn->>DF: SET context (TTL)
        end
    end

    Huginn->>Huginn: Regras de negócio + chamada adquirente (ISO8583)
    Huginn->>PG: INSERT INTO payment_events (append-only, idempotency_key)
    Huginn->>DF: Atualiza status da transação

    Huginn-->>SDK: 200 OK (Approved, JSON)
```

**Serviços envolvidos:** [Muninn](../services/muninn.md) → [Heimdall](../services/heimdall.md) → [Huginn](../services/huginn.md)

## 11.2 Fluxo de Onboarding (Merchant + Device)

1. **Cadastro Lógico:** Merchant criado no [Vanir](../services/vanir.md) via Portal/REST API.
2. **Placement:** [Vanir](../services/vanir.md) decide Home Stamp (consulta capacidade via [Sindri](../services/sindri.md)).
3. **Provisionamento de Cell:** [Brokkr](../services/brokkr.md) cria ou reutiliza Cell, aplicando Cell Template.
4. **Publicação de Topologia:** Eventos `CellUp` e `HomeAssigned` publicados no Kafka Global → [Heimdall](../services/heimdall.md) consome e atualiza cache.
5. **Ativação de Dispositivo:** [Muninn](../services/muninn.md) gera par de chaves no Secure Enclave, envia CSR + ActivationCode para [Svalinn](../services/svalinn.md) (que valida Merchant via [Vanir](../services/vanir.md)), recebe certificado X.509.
6. **Primeira Transação:** [Muninn](../services/muninn.md) consulta mapa do [Heimdall](../services/heimdall.md), estabelece mTLS com Home Cell, transaciona.

**Serviços envolvidos:** [Vanir](../services/vanir.md) → [Sindri](../services/sindri.md) → [Brokkr](../services/brokkr.md) → [Heimdall](../services/heimdall.md) → [Svalinn](../services/svalinn.md) → [Muninn](../services/muninn.md)

## 11.3 Cenários de Chaos Engineering

| Cenário                                  | O Que Validar                                             | Critério de Sucesso                                             |
| :--------------------------------------- | :-------------------------------------------------------- | :-------------------------------------------------------------- |
| Kill PostgreSQL da Cell (5 min)          | SiP ativa, transações continuam, buffer drena ao retornar | Zero transações perdidas, < 500ms latência extra durante SiP    |
| Kill Kafka Global                        | Huginn processa transações (`kafka_fallback` absorve)     | Transações não impactadas. Eventos buffered em `kafka_fallback` |
| Particionar Stamp do Stamp-MGMT (30 min) | Stamp opera autonomamente                                 | Zero impacto em authorize/confirm. Master Data usa cache local  |
| Kafka consumer lag > 30s                 | Alertas disparam, Portal mostra dados stale               | Alerta < 1 min. Portal exibe banner "dados desatualizados"      |
| OOM kill de um Pod Huginn                | K8s reinicia, Muninn faz failover para Spare Cell         | Recovery < 30s. Sem perdas (idempotency_key previne duplicatas) |
