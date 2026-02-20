---
parent: bifrost-platform
section: visao-geral
---

# 1. Visão Geral da Plataforma

O **Bifrost** é uma plataforma global de _Payments-as-Infrastructure_ multi-tenant, desenhada sob uma **Arquitetura Celular**. Entrega infraestrutura lógica dedicada (Single-Tenant Logic) sobre um substrato físico compartilhado (Multi-Tenant Physical).

## 1.1 Pilares Arquiteturais

1. **Inteligência na Borda (Edge-First):** roteamento resolvido no dispositivo pelo Muninn SDK (CSLB), guiado por mapas assinados do Heimdall. Sem load balancers centralizados como SPOF.

2. **Gravidade de Dados (Locality-Aware):** processamento na região de domicílio do Merchant (Home Stamp). Latência sub-200ms. Conformidade nativa com LGPD/GDPR.

3. **Sobrevivência Autônoma (Survival Units):** cada Cell processa transações localmente mesmo desconectada do backbone global (modo SiP). O SiP é gerenciado pelo [Huginn](services/huginn.md) com buffer em PVC local criptografado.

4. **Infraestrutura Orgânica:** escala via mitose em dois níveis — Cells ([Brokkr](services/brokkr.md)) e Stamps ([Sindri](services/sindri.md)). Decisão baseada em métricas agregadas via Thanos/Prometheus.

## 1.2 Topologia Física

A plataforma opera em três camadas concêntricas:

**Nível 1 — Borda (Edge):** [Muninn SDK](services/muninn.md), [Heimdall](services/heimdall.md) REST API, CRL do [Svalinn](services/svalinn.md), WAF Global. Foco em latência e resiliência de bootstrapping.

**Nível 2 — Control Plane Global (Stamp-MGMT):** [Vanir](services/vanir.md), [Sindri](services/sindri.md), [Heimdall](services/heimdall.md), [Svalinn](services/svalinn.md), Kafka Global (KRaft), PostgreSQL Global (+ PostgreSQL Reporting), Observabilidade Global. Otimizado para Consistência (CP).

**Nível 3 — Regional Infrastructure Stamps:** Vários Stamps por região, cada um com [Brokkr](services/brokkr.md), [Huginn](services/huginn.md) (cada Cell com seu PostgreSQL próprio), Dragonfly (1 instância por Stamp, compartilhada entre Cells), observabilidade local. Otimizados para Disponibilidade (AP).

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

## 1.3 Conceitos Fundamentais

| Conceito             | Definição                                                                                                                                                           |
| :------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Stamp**            | Unidade física padrão: 1 Cluster K8s + 1 VPC. Cada Cell dentro do Stamp possui seu próprio PostgreSQL (gerenciado via CloudNativePG). Cada região pode conter N Stamps. |
| **Stamp-MGMT**       | Stamp especial dedicado ao Control Plane Global (Vanir, Sindri, Heimdall, Svalinn, Kafka Global, PostgreSQL Global, observabilidade).                               |
| **Cell**             | Namespace lógico dentro de um Stamp que processa um subconjunto de tenants. Materializada como namespace K8s (`cell-<tenant>-<n>`).                                  |
| **Survival Unit**    | Cada Cell sobrevive sozinha (modo offline/SiP) mesmo desconectada do backbone global.                                                                               |
| **Geo-Partitioning** | Dados fixados fisicamente na região do Merchant (Home Stamp) para conformidade e latência.                                                                           |
| **Append-Only Log**  | Tabela `payment_events` onde transações são registradas por INSERT, sem UPDATE/DELETE. Garante auditoria e rastreabilidade (PCI-DSS).                                 |
| **SiP**              | _Stand-in Processing_. Modo de contingência com transações bufferizadas em PVC criptografado quando o DB está indisponível.                                         |
| **Kafka Fallback**   | Se Kafka estiver indisponível, eventos são persistidos na tabela `kafka_fallback` (PG Cell local) e drenados automaticamente quando Kafka retorna.                    |
