---
id: bifrost-platform
title: Bifrost
type: Solution-Architecture
version: 6.0.0 (Service-Oriented Structure)
compatibility:
  [
    "huginn-v5.0",
    "muninn-v5.0",
    "vanir-v5.0",
    "svalinn-v5.0",
    "heimdall-v5.0",
    "sindri-v5.0",
    "brokkr-v5.0",
  ]
tech_stack:
  [
    "Kubernetes 1.29+",
    "Java 21",
    "Quarkus 3.17.2",
    "REST/JSON/OpenAPI 3.0",
    "ISO8583",
    "PostgreSQL 16+",
    "CloudNativePG Operator",
    "Dragonfly 1.21.1",
    "Apache Kafka 3.7.x (KRaft)",
    "HashiCorp Vault",
    "Keycloak",
  ]
domain: Payments-PaaS
owners: ["Bifrost Platform Team"]
status: Final
---

# Bifrost — Documento de Arquitetura de Solução (SAD)

**Versão:** 6.0.0 | **Status:** Final

O **Bifrost** é uma plataforma global de _Payments-as-Infrastructure_ multi-tenant, desenhada sob uma **Arquitetura Celular**. Entrega infraestrutura lógica dedicada (Single-Tenant Logic) sobre um substrato físico compartilhado (Multi-Tenant Physical).

---

## Estrutura do Documento

```
v2/
├── README.md                    ← você está aqui
├── 01-visao-geral.md            # Pilares, Topologia, Conceitos
├── 02-padroes-globais.md        # Padrões aplicados a todos os serviços
├── services/
│   ├── _TEMPLATE.md             # Template para novos serviços
│   ├── huginn.md                # Gateway de Pagamentos
│   ├── muninn.md                # Client SDK
│   ├── vanir.md                 # Control Plane / Master Data
│   ├── svalinn.md               # Segurança e PKI
│   ├── heimdall.md              # Discovery Service
│   ├── sindri.md                # Operador de Infraestrutura Global
│   └── brokkr.md                # Operador de Cells Local
├── tools/
│   └── ferramentas.md           # CLI, BFF, Portal
├── flows/
│   └── fluxos-cross-service.md  # Autorização, Onboarding, Chaos
├── operations/
│   ├── cost-model.md            # Modelo de custos
│   └── dashboards.md            # Dashboards obrigatórios
└── adrs/
    └── decisoes-arquiteturais.md # ADR-001 a ADR-029
```

---

## Serviços Core

| Serviço | Domínio | Runtime | Localização | Descrição |
| :------ | :------ | :------ | :---------- | :-------- |
| [Huginn](services/huginn.md) | Transactional | Java 21 / Quarkus 3.x | Cell (Stamps Regionais) | Gateway de Pagamentos — authorize, confirm (X202), undo (X420), refund, reverse (X400). Usa b8583 para ISO8583 (versão por Dialect) |
| [Muninn](services/muninn.md) | Edge | Kotlin/Swift/C++/Node.js | Device (client-side) | Client SDK — CSLB, mTLS, failover |
| [Vanir](services/vanir.md) | Control Plane | Java 21 / Quarkus 3.x | Stamp-MGMT | Master Data, Placement, Topologia |
| [Svalinn](services/svalinn.md) | Control Plane | Java 21 / Quarkus 3.x | Stamp-MGMT | PKI, Certificados, mTLS |
| [Heimdall](services/heimdall.md) | Control Plane | Java 21 / Quarkus 3.x | Stamp-MGMT | Discovery — mapas de topologia assinados |
| [Sindri](services/sindri.md) | Infrastructure | Go 1.22 | Stamp-MGMT | Operador Global — provisiona Stamps |
| [Brokkr](services/brokkr.md) | Infrastructure | Go 1.22 | Stamp Regional | Operador Local — gerencia Cells |

---

## Topologia

```mermaid
graph TB
    subgraph Client_Layer ["Nível 1: Borda"]
        SDK["Muninn SDK"]
        WAF["WAF / CDN"]
    end

    subgraph Global_CP ["Nível 2: Stamp-MGMT (Control Plane)"]
        Sindri["Sindri"]
        Vanir["Vanir (Master Data + Topologia)"]
        Heimdall["Heimdall (Discovery API)"]
        Svalinn["Svalinn (PKI)"]
        KAFKAG["Kafka Global (KRaft)"]
        PGGLOBAL["PostgreSQL Global + Reporting DB"]
    end

    subgraph Stamps ["Nível 3: Regional Stamps"]
        StampA["Stamp BR-South"]
        StampB["Stamp BR-Southeast"]
    end

    SDK --> WAF
    WAF --> Heimdall
    Heimdall --> SDK

    Sindri --> StampA
    Sindri --> StampB

    Vanir --> StampA
    Vanir --> StampB

    Svalinn --> StampA
    Svalinn --> StampB

    StampA -.->|Kafka publish| PGGLOBAL
    StampB -.->|Kafka publish| PGGLOBAL
```

---

## Navegação Rápida

- **Fundamentos:** [Visão Geral](01-visao-geral.md) · [Padrões Globais](02-padroes-globais.md)
- **Serviços:** [Huginn](services/huginn.md) · [Muninn](services/muninn.md) · [Vanir](services/vanir.md) · [Svalinn](services/svalinn.md) · [Heimdall](services/heimdall.md) · [Sindri](services/sindri.md) · [Brokkr](services/brokkr.md)
- **Ferramentas:** [CLI, BFF, Portal](tools/ferramentas.md)
- **Fluxos:** [Cross-Service](flows/fluxos-cross-service.md)
- **Operações:** [Cost Model](operations/cost-model.md) · [Dashboards](operations/dashboards.md)
- **Decisões:** [ADRs](adrs/decisoes-arquiteturais.md)
- **Novo Serviço?** Use o [Template](services/_TEMPLATE.md)

---

## Histórico de Versões

| Versão | Data       | Descrição                                                                                                                |
| ------ | ---------- | ------------------------------------------------------------------------------------------------------------------------ |
| 6.0.0  | 2026-02-19 | **Kafka Global.** Substituição total do RabbitMQ por Apache Kafka (KRaft). Remoção do Outbox Pattern. Novo padrão Kafka Fallback (buffer local em PG quando Kafka indisponível). ADR-029. |
| 5.3.0  | 2026-02-19 | **Cache L1+L2 explicitado (deprecated).** Arquitetura em duas camadas (Caffeine L1 + Dragonfly L2). Foi posteriormente substituída por L2-only para eliminar custo linear por pod. |
| 5.2.0  | 2026-02-19 | **Simplificação Gateway.** Remoção de settlement/Forseti, Event Sourcing/CQRS, Projector/CDC. Modelo de dados simplificado para gateway transacional. |
| 5.1.0  | 2026-02-19 | **PostgreSQL por Cell.** Substituição do YugabyteDB por PostgreSQL (CloudNativePG). Centralização de dados via Outbox Pattern + RabbitMQ. Novo ADR-028. |
| 5.0.0  | 2026-02-19 | **Reestruturação por Serviço.** Documento reorganizado para ser consumido por agentes de IA. Cada serviço é self-contained. |
| 4.1.0  | 2026-02-19 | Remoção do Hash Chain (SHA-256). Auditoria via log append-only nativo.                                                   |
| 4.0.0  | 2026-02-19 | Simplificação Arquitetural. Remoção de Yggdrasil, Bifrost Chain, MinIO, gRPC. Absorção de Mimir no Huginn.               |
| 3.0.0  | 2026-01-09 | Bifrost Chain Architecture com Consenso PoA.                                                                             |
