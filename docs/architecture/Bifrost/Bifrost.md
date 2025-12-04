---
id: bifrost-platform
title: Bifrost
type: Solution-Architecture
version: 2.4.0 (Stamp-MGMT Canonical Model)
compatibility:
  [
    "huginn-v2.2",
    "yggdrasil-v2.2",
    "muninn-v2.2",
    "vanir-v2.2",
    "svalinn-v2.2",
    "heimdall-v2.2",
  ]
tech_stack:
  [
    "Kubernetes",
    "Go 1.22",
    "gRPC/Protobuf",
    "ISO8583",
    "Dragonfly",
    "Keycloak",
    "YugabyteDB",
  ]
domain: Payments-PaaS
owners: ["Bifrost Platform Team"]
status: Draft
---

# 🌈 Bifrost

## Sumário

- [🌈 Bifrost](#bifrost)
  - [Histórico de Versões](#hist-rico-de-vers-es)
  - [0. Glossário Ubíquo (Domain Dictionary)](#0-gloss-rio-ub-quo-domain-dictionary)
  - [1. Sumário Executivo](#1-sum-rio-executivo)
  - [2. Stack Tecnológico](#2-stack-tecnol-gico)
    - [2.1 Componentes Globais & Ferramentas](#2-1-componentes-globais-ferramentas)
    - [2.2 Bibliotecas e SDKs Internos](#2-2-bibliotecas-e-sdks-internos)
    - [2.3 Estratégia de Computação ([ADR-BIFROST-07])](#2-3-estrat-gia-de-computa-o-adr-bifrost-07)
    - [2.4 Configurações de Infraestrutura](#2-4-configura-es-de-infraestrutura)
  - [3. Princípios e Arquitetura (Visão Estática)](#3-princ-pios-e-arquitetura-vis-o-est-tica)
    - [3.1 Drivers Arquiteturais](#3-1-drivers-arquiteturais)
    - [3.2 Visão C4 (Contexto e Containers)](#3-2-vis-o-c4-contexto-e-containers)
    - [3.3 Topologia de Infraestrutura Física ([ADR-BIFROST-08])](#3-3-topologia-de-infraestrutura-f-sica-adr-bifrost-08)
    - [3.3.1 Origem do Nome — Stamp](#3-3-1-origem-do-nome-stamp)
    - [3.4 Topologia de Deployment (Kubernetes)](#3-4-topologia-de-deployment-kubernetes)
  - [4. Fluxos e Ciclos de Vida (Visão Dinâmica)](#4-fluxos-e-ciclos-de-vida-vis-o-din-mica)
    - [4.1 O Caminho do Dado (Data Routing Path)](#4-1-o-caminho-do-dado-data-routing-path)
    - [4.3 Fluxo de Leitura Otimizado (Query) ([ADR-BIFROST-11])](#4-3-fluxo-de-leitura-otimizado-query-adr-bifrost-11)
  - [5. Resiliência e Continuidade](#5-resili-ncia-e-continuidade)
    - [5.1 Survival Units (Unidades de Sobrevivência)](#5-1-survival-units-unidades-de-sobreviv-ncia)
    - [5.2 Stand-in Processing (SiP)](#5-2-stand-in-processing-sip)
    - [5.3 Redução de Blast Radius (Contenção de Danos)](#5-3-redu-o-de-blast-radius-conten-o-de-danos)
    - [5.4 Circuit Breakers e Fallbacks](#5-4-circuit-breakers-e-fallbacks)
    - [5.5 Consistência Eventual e Garantias](#5-5-consist-ncia-eventual-e-garantias)
    - [5.6 Disaster Recovery (DR)](#5-6-disaster-recovery-dr)
    - [5.7 SLIs/SLAs de Resiliência e Roteamento](#5-7-slis-slas-de-resili-ncia-e-roteamento)
    - [5.8 Fluxo de Failover entre Stamps (Hot Data Pinned)](#5-8-fluxo-de-failover-entre-stamps-hot-data-pinned)
    - [5.9 Ciclo de Vida de Entidades (State Machine)](#5-9-ciclo-de-vida-de-entidades-state-machine)
  - [6. Governança e Operação](#6-governan-a-e-opera-o)
    - [Visão do Control Plane](#vis-o-do-control-plane)
    - [6.1 Matriz de Autenticação (Zero Trust) ([ADR-BIFROST-10])](#6-1-matriz-de-autentica-o-zero-trust-adr-bifrost-10)
    - [6.2 Governança de Tenants](#6-2-governan-a-de-tenants)
    - [6.3 Estratégia de Deployment Zero-Downtime](#6-3-estrat-gia-de-deployment-zero-downtime)
  - [7. Observabilidade e Telemetria](#7-observabilidade-e-telemetria)
    - [7.1 Tracing Distribuído (W3C Trace Context)](#7-1-tracing-distribu-do-w3c-trace-context)
    - [7.2 Logs Estruturados](#7-2-logs-estruturados)
    - [7.3 Métricas Douradas (RED Method)](#7-3-m-tricas-douradas-red-method)
    - [7.4 Metas de Nível de Serviço (SLIs/SLOs)](#7-4-metas-de-n-vel-de-servi-o-slis-slos)
  - [8. Especificações de Interfaces (Contratos)](#8-especifica-es-de-interfaces-contratos)
    - [8.1 Contrato Público SDK → Huginn (Gateway)](#8-1-contrato-p-blico-sdk-huginn-gateway)
    - [8.2 Contrato Discovery (SDK → Heimdall)](#8-2-contrato-discovery-sdk-heimdall)
    - [8.3 API de Gestão de Entidades (REST/OpenAPI)](#8-3-api-de-gest-o-de-entidades-rest-openapi)
    - [8.4 Matriz de Interfaces e SLAs](#8-4-matriz-de-interfaces-e-slas)
  - [9. Dependências Explícitas](#9-depend-ncias-expl-citas)
    - [Mapa Visual de Dependências (Bifrost)](#mapa-visual-de-depend-ncias-bifrost)
  - [10. Registros de Decisão Arquitetural (ADRs)](#10-registros-de-decis-o-arquitetural-adrs)

**Tipo:** Documento de Arquitetura de Solução (SAD)
**Versão:** 2.2.0 (Audit-Remediation)
**Status:** Draft

---

## Histórico de Versões

| Versão | Data       | Autor                 | Descrição                                                                                                                                                                |
| ------ | ---------- | --------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 2.4.0  | 2025-12-03 | Technical Writer (AI) | Introdução do conceito de Stamp‑MGMT (Control Plane Global) e alinhamento do modelo canônico de componentes globais, computação e deployment com o ADR-BIFROST-07. |
| 2.3.0  | 2025-11-28 | Technical Writer (AI) | Migração de Redis para Dragonfly (Cache L2). Atualização de diagramas e inclusão de ADR-BIFROST-21.                                                                      |
| 2.2.0  | 2025-11-28 | Technical Writer (AI) | Correção de inconsistências arquiteturais (Audit V2). Atualização para Go 1.22. Remoção de Memcached. Atualização do fluxo de Onboarding via Vanir. Namespacing de ADRs. |
| 2.1.0  | 2025-11-27 | Bifrost Architect     | Refatoração completa para o Golden Template. Adição de ADRs 01-14. Inclusão de analogia mitológica. Preservação de diagramas C4 e contratos Protobuf.                    |

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                 | Definição                                                                                                                                                                                                                                                                                                  |
| --------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Bifrost**           | Plataforma global de _Payments-as-Infrastructure_ multi-tenant. O sistema como um todo.                                                                                                                                                                                                                    |
| **Huginn**            | O "Cérebro". Unidade computacional (Compute Shard) stateless onde roda a lógica de domínio e regras de negócio.                                                                                                                                                                                            |
| **Muninn**            | O "Mensageiro". SDK inteligente que roda no dispositivo do cliente, responsável por coleta de dados e roteamento (CSLB).                                                                                                                                                                                   |
| **Yggdrasil**         | A "Árvore da Vida". Malha de dados distribuída (_Data Mesh_) que abstrai a complexidade de armazenamento global.                                                                                                                                                                                           |
| **Heimdall**          | O "Vigia". Serviço de descoberta que entrega o mapa de topologia para os clientes saberem onde conectar.                                                                                                                                                                                                   |
| **Sindri**            | O "Arquiteto". Operador Global que provisiona Clusters Físicos (Stamps) na nuvem quando a capacidade regional esgota.                                                                                                                                                                                      |
| **Brokkr**            | O "Ferreiro". Operador Local (por Cluster) que gerencia o ciclo de vida lógico das Células (UBCs) dentro de um Stamp.                                                                                                                                                                                      |
| **Vanir**             | O "Vidente". Hub Global de Master Data e Placement. Fonte única de verdade para dados cadastrais (Merchants, Devices).                                                                                                                                                                                     |
| **Stamp**             | Unidade física padrão composta por 1 Cluster Kubernetes, 1 Cluster de Dados e 1 VPC, localizada em uma região específica. Representa o bloco fundamental de infraestrutura no Bifrost, definindo isolamento físico, blast radius e limites de escala horizontal. Cada região pode conter múltiplos Stamps. |
| **Stamp‑MGMT**        | Stamp especial dedicado ao Control Plane Global, seguindo o mesmo modelo físico de um Stamp (1 Cluster Kubernetes + 1 Cluster de Dados + 1 VPC), mas onde residem os componentes stateful globais da plataforma (Yugabyte Global, MinIO Global, Vault, RabbitMQ Global e observabilidade). Todos os serviços globais da plataforma residem aqui. |
| **Survival Unit**     | Conceito arquitetural onde cada Célula é capaz de sobreviver sozinha (modo offline) mesmo se desconectada do resto do mundo.                                                                                                                                                                               |
| **Yggdrasil Sidecar** | Proxy de dados (Data Plane) acoplado ao Pod do Huginn. Resolve cache, mTLS, localização de dados e bufferização (SiP).                                                                                                                                                                                     |
| **Geo-Partitioning**  | Estratégia de fixar dados fisicamente em regiões geográficas específicas (ex: Dados BR no Brasil) para conformidade e baixa latência.                                                                                                                                                                      |
| **Locality-Aware**    | Capacidade do sistema de reconhecer a origem da chamada e roteá-la para a infraestrutura física mais próxima dos dados.                                                                                                                                                                                    |
| **CQRS**              | _Command Query Responsibility Segregation_. Padrão que separa a via de escrita (rápida, append-only) da via de leitura (projeções otimizadas).                                                                                                                                                             |
| **Event Sourcing**    | Paradigma onde o estado não é guardado, mas sim derivado de um histórico imutável de eventos (_Event Journal_).                                                                                                                                                                                            |
| **SiP**               | _Stand-in Processing_. Modo de contingência onde transações são aceitas e bufferizadas em disco local quando o banco global está indisponível.                                                                                                                                                             |
| **Anycast**           | Metodologia de rede onde um único IP global roteia o tráfego automaticamente para o Data Center mais próximo do usuário.                                                                                                                                                                                   |
| **Entity**            | Objeto de domínio persistido (ex: Merchant, Terminal). Possui identidade única e ciclo de vida gerenciado.                                                                                                                                                                                                 |
| **Command**           | Intenção de mudança de estado (ex: `CreateMerchant`). Operação de escrita, síncrona ou assíncrona.                                                                                                                                                                                                         |
| **Query**             | Pedido de leitura de dados (ex: `GetMerchant`). Operação idempotente, servida por projeções ou cache.                                                                                                                                                                                                      |
| **Projection**        | Visão desnormalizada e otimizada para leitura de uma ou mais entidades, atualizada via eventos.                                                                                                                                                                                                            |
| **Event**             | Fato imutável ocorrido no passado (ex: `MerchantCreated`). Gatilho para reações no sistema.                                                                                                                                                                                                                |

---

## 1. Sumário Executivo

O **Bifrost** é uma plataforma global de _Payments-as-Infrastructure_, projetada sob uma **Arquitetura Celular Bio-Inspirada**.

> **Nota Mitológica:** Na mitologia nórdica, Bifrost é a ponte arco-íris que conecta Midgard (Terra) a Asgard (Reino dos Deuses). Analogamente, esta plataforma é a ponte segura e resiliente que conecta o mundo físico dos pagamentos (Lojistas/Portadores) ao mundo digital do processamento financeiro (Bancos/Adquirentes).

Diferente de gateways monolíticos ou de microsserviços tradicionais, o Bifrost opera como um organismo descentralizado, onde a inteligência é empurrada para as pontas e a infraestrutura se autogerencia. A solução entrega infraestrutura lógica dedicada (Single-Tenant Logic) sobre um substrato físico compartilhado (Multi-Tenant Physical), alicerçada em quatro pilares estratégicos:

1.  **Inteligência na Borda (Edge-First) ([ADR-BIFROST-09]):** Eliminamos Load Balancers centralizados (SPOF). O roteamento é resolvido no dispositivo pelo **Muninn SDK** (Client-Side Load Balancing), guiado pelo mapa estático do **Heimdall**. Isso remove gargalos de rede e reduz a latência do primeiro salto.
2.  **Gravidade de Dados (Locality-Aware):** Adotamos o paradigma "Bring Compute to Data". O processamento ocorre fisicamente na região de domicílio do Merchant, garantindo latência sub-200ms e conformidade nativa com leis de residência de dados (GDPR/LGPD).
3.  **Sobrevivência Autônoma (Survival Units):** Cada Célula (UBC) é desenhada para processar vendas localmente (Offline/SiP) mesmo se desconectada do backbone global, garantindo disponibilidade (AP) extrema em cenários de partição de rede.
4.  **Infraestrutura Orgânica:** O sistema escala via mitose em dois níveis: Células (geridas pelo operador local **Brokkr**) e Clusters Físicos (forjados pelo provisionador global **Sindri**), permitindo crescimento horizontal infinito.

---

## 2. Stack Tecnológico

A plataforma adota uma estratégia **Polyglot mas Padronizada**. Priorizamos tecnologias Cloud-Native e Open Source para evitar _Vendor Lock-in_, garantindo que o Bifrost possa rodar em qualquer provedor de nuvem ou _on-premise_.

| Domínio           | Componente                   | Tecnologia / Padrão                                    | Justificativa Arquitetural                                                                                                          |
| :---------------- | :--------------------------- | :----------------------------------------------------- | :---------------------------------------------------------------------------------------------------------------------------------- |
| **Client & Edge** | **Muninn SDK**               | Kotlin, Swift, C++, Node.js, Go                        | **Ubiqüidade:** Cobertura total de ecossistemas (POS, Mobile, Backend). O SDK é "burro" em regras, mas "inteligente" em roteamento. |
|                   | **Discovery**                | CDN Global (Cloudflare) + DNS Seed                     | **Availability:** Entrega de topologia estática com cache agressivo na borda (< 5ms).                                               |
| **Compute**       | **Runtime**                  | **Go (Golang) 1.22+**                                  | **Efficiency:** Baixo footprint de memória e alta concorrência para os milhares de Yggdrasil Sidecars e Gateways.                   |
|                   | **Orquestração**             | **Kubernetes 1.29.x**                                  | **Portabilidade:** Abstração de infraestrutura e gestão de ciclo de vida (StatefulSets/Operators).                                  |
|                   | **Protocolos**               | gRPC (Interno) / ISO 8583 (Externo)                    | **Performance vs. Legado:** Performance binária interna vs. Compatibilidade bancária externa.                                       |
| **Data Plane**    | **Distributed DB**           | **YugabyteDB 2.20.x (LTS)** (LSM-Tree)                 | **Geo-Scale:** Banco nativamente distribuído para Dados Transacionais (Hot) e Config (Replicados). ([ADR-BIFROST-04])               |
|                   | **Data Mesh**                | **Yggdrasil Core** (Rust) / **Yggdrasil Sidecar** (Go) | **Abstraction:** Camada de acesso a dados que resolve topologia, cache e resiliência (SiP).                                         |
|                   | **Operational Intelligence** | **Mimir System** (YugabyteDB)                          | **Read-Side:** Sistema dedicado para busca, relatórios e dashboards (CQRS). Ver [Mimir](../Mimir/Mimir.md).                         |
|                   | **Lifecycle & Growth**       | **Vanir System** (Go + YugabyteDB)                     | **Management:** Sistema de Onboarding, Workflow e Gestão de Entidades (Merchants/Devices). Ver [Vanir](../Vanir/Vanir.md).          |
|                   | **Cache**                    | **Dragonfly v1.x** (Multi-Threaded)                    | **Speed:** Camadas de proteção para evitar _hot-spots_ no disco. Substitui Redis.                                                   |
|                   | **Event Bus**                | **RabbitMQ 3.13.x**                                    | **Decoupling:** Mensageria assíncrona para propagação de eventos de domínio.                                                        |
| **Infra & Ops**   | **Automation**               | **Sindri** (Global) + **Brokkr** (Local)               | **Self-Driving:** Sindri provisiona Clusters (Crossplane/CAPI); Brokkr gerencia Células.                                            |
| **Security**      | **Auth**                     | **Svalinn (PKI)** / Keycloak                           | **Zero-Trust:** mTLS obrigatório para comunicação entre serviços; OIDC para humanos.                                                |
|                   | **Secrets & Certs**          | **Vault** / **cert-manager**                           | **Protection:** Gestão de segredos e automação de certificados (Workload Identity).                                                 |
|                   | **Object Storage**           | **MinIO**                                              | **S3 Compatible:** Armazenamento de Topology Maps (Heimdall) e Backups (DR).                                                        |

> Ambiente dev/CI: serviços que dependem de APIs AWS devem usar **LocalStack** (mock S3/Dynamo/STS) conforme [ADR-BIFROST-23](./ADR/ADR-BIFROST-23.md). Não aplicar em staging/prod.

### 2.1 Componentes Globais & Ferramentas

Além dos subsistemas, o Bifrost possui componentes transversais de governança:

| Nome Técnico          | Tipo              | Stack           | Responsabilidade                                                                                                     | Origem / ADR     |
| :-------------------- | :---------------- | :-------------- | :------------------------------------------------------------------------------------------------------------------- | :--------------- |
| `bifrost-cli`         | **CLI Tool**      | Go 1.21+        | Ferramenta de linha de comando para SREs e Operadores. Interage com Sindri, Heimdall e Svalinn para gestão de frota. | `ADR-BIFROST-13` |
| `bifrost-console-bff` | **Service** (BFF) | Go / Node.js    | Backend-for-Frontend que agrega APIs do Sindri, Heimdall e Svalinn para o Portal Administrativo.                     | `ADR-SVALINN-09` |
| `bifrost-portal`      | **Frontend**      | React / Next.js | Console Web unificado para gestão da plataforma (visão de Stamps, UBCs, Merchants).                                  | _Implícito_      |
| `bifrost-global-meta` | **Database**      | YugabyteDB      | Cluster YugabyteDB executado em Kubernetes via Operator no Stamp‑MGMT; nenhuma dependência de DB gerenciado fora do cluster. Armazena metadados de todos os sistemas (Topologia, Users, Policies). | `ADR-BIFROST-04` |


> **Política de localização dos componentes globais:**
>
> - `bifrost-cli`, `bifrost-console-bff` e `bifrost-portal` consomem exclusivamente endpoints `*.mgmt.bifrost.internal` expostos via Ingress no Stamp‑MGMT.
> - `bifrost-global-meta` é acessado apenas a partir de workloads executando no Stamp‑MGMT, via serviços internos do cluster Kubernetes.

### 2.2 Bibliotecas e SDKs Internos

| Nome da Lib         | Linguagem | Propósito                                                                                    | Origem           |
| :------------------ | :-------- | :------------------------------------------------------------------------------------------- | :--------------- |
| `bifrost-go-common` | Go        | Lib base com logging (Zap), tracing (OTEL), metrics (Prometheus) e interceptors gRPC padrão. | `ADR-BIFROST-14` |
| `bifrost-proto`     | Protobuf  | Repositório central de contratos `.proto` de toda a plataforma.                              | `ADR-BIFROST-13` |

### 2.3 Estratégia de Computação ([ADR-BIFROST-07])

Adotamos a estratégia **"Everything on Kubernetes"**, tratando o Data Center como um computador único. Isso inclui não apenas aplicações stateless, mas também cargas de trabalho stateful críticas como o YugabyteDB e filas de mensagens.

Utilizamos **StatefulSets** para garantir identidade de rede estável e persistência de volumes (PVC) para componentes como o YugabyteDB e o buffer de SiP do Yggdrasil Sidecar. Isso permite que a infraestrutura se cure automaticamente (Self-Healing) mantendo a integridade dos dados.

Os serviços globais do Plano de Controle também seguem essa regra: Yugabyte Global (`bifrost-global-meta`), RabbitMQ Global, Vault, MinIO e a stack de observabilidade (Thanos/Loki/Jaeger) são sempre deployados como workloads de Kubernetes (Operators + StatefulSets) dentro do Stamp‑MGMT. Dessa forma, o [ADR-BIFROST-07] se materializa no Stamp‑MGMT como um plano de computação único e auto-contido, sem dependências de serviços gerenciados externos para o Control Plane Global.


### 2.4 Configurações de Infraestrutura

Definições padronizadas para garantir consistência e performance.

| Componente     | Parâmetro                | Valor / Política         | Justificativa                                                        |
| :------------- | :----------------------- | :----------------------- | :------------------------------------------------------------------- |
| **Dragonfly**  | `cache_mode`             | `true` (LRU)             | Evita OOM eliminando chaves menos usadas.                            |
|                | `default-ttl`            | `3600s` (1h)             | Evita dados obsoletos (stale data) por tempo indefinido.             |
| **YugabyteDB** | `ysql_enable_packed_row` | `true`                   | Otimização de storage para tabelas com muitas colunas.               |
|                | `ysql_max_connections`   | `2000`                   | Limite de conexões por TServer (gerido pelo Yggdrasil Sidecar).      |
| **RabbitMQ**   | `exchange_type`          | `topic`                  | Flexibilidade de roteamento por chave (ex: `payment.authorized.br`). |
|                | `dlq_policy`             | `x-dead-letter-exchange` | Mensagens não processadas após 3 retries vão para DLQ.               |

---

## 3. Princípios e Arquitetura (Visão Estática)

Esta seção detalha a filosofia de design e a organização estrutural dos componentes, do nível macro (Global) ao micro (Físico).

### 3.1 Drivers Arquiteturais

A arquitetura do Bifrost resolve o trilema de **Consistência, Latência e Disponibilidade** através de decisões rígidas que moldam o comportamento do sistema:

1.  **Locality-Aware (Geo-Partitioning):** O tráfego de entrada é roteado estritamente para a região onde os dados residem. Respeitamos a velocidade da luz; não fazemos transações transatlânticas síncronas.
2.  **CQRS & Event Sourcing:** A escrita é sempre um _APPEND_ (rápido e imutável) em um Journal sequencial. O estado atual (saldo) é uma projeção reconstruída, garantindo auditabilidade total e performance de escrita.
3.  **Universal Compute Plane:** Todos os componentes, incluindo cargas de trabalho stateful (Bancos de Dados), rodam em Kubernetes. Isso trata o Data Center como um computador único e abstrai diferenças entre AWS, Azure e GCP.

#### 3.1.1 Otimização de Storage LSM ([ADR-BIFROST-06])

O modelo de persistência alinha a natureza do **Event Sourcing** (Append-Only) com a estrutura física **LSM-Tree** do YugabyteDB. Evitamos updates destrutivos no Journal; correções são feitas via eventos compensatórios. Isso maximiza o throughput de escrita sequencial e minimiza a amplificação de escrita durante compactações.

#### Fluxo Lógico de Escrita e Projeção (Event Sourcing)

```mermaid
flowchart TD
    classDef compute fill:#fff,stroke:#333,stroke-width:2px,color:#000
    classDef storage fill:#f3e5f5,stroke:#7b1fa2,stroke-width:2px,color:#000
    classDef note fill:#fff9c4,stroke:#fbc02d,color:#000

    subgraph Write_Side ["Write Side (Latency Critical)"]
        direction TB
        style Write_Side fill:#ffebee,stroke:#d32f2f,color:#000
        Huginn[🐦 Huginn Orchestrator]:::compute -->|1. Gera Evento| YSidecar[🧭 Yggdrasil Sidecar]:::compute
        YSidecar -->|2. Append Only| Journal[(🐘 YugabyteDB<br/>Table: Journal)]:::storage
    end

    subgraph Read_Side ["Read Side (Projeção Async)"]
        direction TB
        style Read_Side fill:#e3f2fd,stroke:#1976d2,color:#000
        Journal -.->|Async Stream / CDC| Projector[🎥 Projector Service]:::compute
        Projector -->|Upsert State| ReadDB[(Dragonfly/Cache L2)]:::storage
        YSidecar -->|3. Update Local Cache| L1_Cache[🧠 L1 Cache RAM]
    end

    NoteNode["📝 Read-Your-Own-Writes:<br/>Yggdrasil Sidecar atualiza cache local<br/>imediatamente após o Append."]:::note
    YSidecar -.- NoteNode
```

### 3.2 Visão C4 (Contexto e Containers)

Utilizamos o modelo C4 para documentar as fronteiras do sistema em diferentes níveis de zoom.

#### 3.2.1 Diagrama de Contexto (Nível 1)

Visão macroscópica que situa o Bifrost no ecossistema financeiro, intermediando a relação entre o Portador, o Lojista e as Adquirentes.

<!-- ANEXO A: Diagramas C4 -->

```mermaid
C4Context
    title Diagrama de Contexto - Plataforma Bifrost

    Person(shopper, "Portador do Cartão", "Cliente final")
    Person(merchant, "Lojista / Merchant", "Cliente da plataforma")

    System_Boundary(bifrost_boundary, "Bifrost Payment Platform") {
        System(bifrost, "Bifrost Core", "Plataforma global de pagamentos (Huginn + Yggdrasil).")
        System(svalinn, "Svalinn (PKI)", "Autoridade Certificadora Global.")
    }

    System_Ext(idp, "Keycloak (IDP)", "Gestão de Acesso Humano")
    System_Ext(acquirer, "Adquirentes", "Cielo, Rede, Stone")

    Rel(shopper, bifrost, "Pagamento", "NFC/Chip")
    Rel(merchant, idp, "Portal", "OIDC")
    Rel(bifrost, svalinn, "Identidade mTLS", "gRPC")
    Rel(bifrost, acquirer, "Autorização", "ISO 8583")
```

#### 3.2.2 Diagrama de Containers Multi-Cloud (Nível 2)

Visão da distribuição global, separando o **Controle** (Gestão de Metadados, Global) da **Execução** (Processamento de Vendas, Regional). Note a estratégia Multi-Cloud para evitar dependência de um único provedor. Componentes alinhados ao stack atual (Huginn + Yggdrasil Sidecar, Dragonfly, Yugabyte, RabbitMQ).

```mermaid
C4Container
    title Diagrama de Containers - Visão Geral Bifrost

    Person(sdk, "Muninn SDK", "Cliente com CSLB")

    System_Boundary(bifrost_boundary, "Bifrost Platform") {
        Container(gateway, "Ingress / UBC Gateway", "Envoy/gRPC", "Termina mTLS e encaminha para Huginn")
        Container(huginn, "Huginn (Compute)", "Go/gRPC", "Orquestração de pagamentos; stateless")
        Container(sidecar, "Yggdrasil Sidecar", "Go/gRPC", "Data Plane local; cache L1; SiP buffer")
        ContainerDb(dragonfly, "Dragonfly (L2 Cache)", "Multi-Threaded", "Cache L2 e projeções")
        ContainerDb(yugabyte, "YugabyteDB", "YSQL", "Journal / Event Store")
        ContainerQueue(rabbit, "RabbitMQ", "AMQP", "Event Bus")

        Rel(gateway, huginn, "Roteia", "gRPC")
        Rel(huginn, sidecar, "I/O de Dados", "gRPC localhost")
        Rel(sidecar, yugabyte, "Read/Write", "YSQL (Smart Routing)")
        Rel(sidecar, dragonfly, "Read/Cache", "RESP")
        Rel(huginn, rabbit, "Publica eventos", "AMQP")
        Rel(rabbit, sidecar, "Consome eventos (CDC/Projeção)", "Async")
    }
    Rel(sdk, gateway, "mTLS", "HTTP/2 + Protobuf")
```

### 3.3 Topologia de Infraestrutura Física ([ADR-BIFROST-08])

A robustez do Bifrost advém de sua topologia "Bonecas Russas". Em vez de um cluster gigante e frágil, dividimos a infraestrutura em compartimentos estanques.

1.  **Nível 1: Borda e Cliente (The Edge):**
    - **Propósito:** Velocidade e Proteção. Camada stateless que absorve tráfego e mitiga DDoS.
    - **Componentes:** Muninn SDK, CDN (Heimdall), WAF Global.
2.  **Nível 2: Plano de Controle Global (The Brain):**
    - **Propósito:** Governança e Inteligência. Detém a "Fonte da Verdade" sobre a topologia. Otimizado para Consistência (CP).
    - **Componentes:** Sindri, Yggdrasil Controller, Svalinn, Vanir, executando no Stamp‑MGMT.
3.  **Nível 3: Regional Infrastructure Stamps (The Factory):**
    - **Propósito:** Força Bruta e Persistência. Onde a transação ocorre. Limitamos o _Blast Radius_ dividindo a região em múltiplos **Stamps** isolados.
    - **Componentes:** Clusters Kubernetes, YugabyteDB Shards, Brokkr, Células (UBCs).

```mermaid
graph TB
    subgraph Client_Layer ["📱 Nível 1: Borda"]
        SDK["📦 Muninn SDK"]
        WAF["🛡️ WAF Global"]
    end

    subgraph Global_CP ["🌍 Nível 2: Control Plane"]
        Sindri["🔥 Sindri"]
        Svalinn["🛡️ Svalinn"]
        Vanir["👁 Vanir"]
    end

    subgraph Region_AWS ["🏗️ Nível 3: Regional Stamps"]
        subgraph Stamp_01 ["Stamp A"]
            Brokkr1["🔨 Brokkr"]
            subgraph UBC_01 ["🔹 Célula 01"]
                Huginn1["🐦 Huginn"]
            end
        end
    end

    SDK --> WAF --> Stamp_01
    SDK -.->|Onboarding| Vanir
    Vanir -.->|Provisiona| Sindri
    Sindri -.->|Gerencia| Brokkr1
```

### 3.3.1 Origem do Nome — Stamp

O termo _Stamp_ vem do conceito de "carimbo geográfico". Um Stamp representa um selo físico padronizado (Cluster Kubernetes + Cluster de Dados + VPC) que é colocado no mapa de infraestrutura para indicar presença regional. A metáfora reforça que cada Stamp é uma unidade isolada, replicável e com blast radius controlado, usada para expansão e rotação de capacidade nas regiões. É o “carimbo” que define onde parte do Bifrost existe fisicamente.


### 3.3.2 Topologia do Stamp‑MGMT (Control Plane Global)

O **Stamp‑MGMT** é um Stamp dedicado exclusivamente ao Plano de Controle Global. Ele não processa diretamente o tráfego transacional de merchants; em vez disso, concentra os serviços que governam e descrevem a malha de Stamps regionais.

- **Camada de Experiência:** `bifrost-portal` (frontend) e `bifrost-console-bff` (BFF), expostos via DNS interno `*.mgmt.bifrost.internal`.
- **Serviços de Governança:** Sindri, Vanir, Heimdall e Svalinn, responsáveis respectivamente por provisionamento de Stamps, master data & placement, publicação de topologia e identidade/mTLS.
- **Plano de Dados Global:** YugabyteDB Global (`bifrost-global-meta`), RabbitMQ Global, Vault, MinIO Global e a stack de observabilidade (Thanos/Loki/Jaeger).

```mermaid
C4Container
    title Topologia do Stamp-MGMT (Control Plane Global)

    Person(portal_user, "Operador Humano", "SRE / Plataforma")

    System_Boundary(mgmt_stamp, "Stamp-MGMT") {
        Container(portal, "bifrost-portal", "React / Next.js", "Console Web")
        Container(bff, "bifrost-console-bff", "Go / Node.js", "BFF do Portal")
        Container(sindri, "Sindri", "Go", "Provisionador Global de Stamps")
        Container(vanir, "Vanir", "Go + YugabyteDB", "Master Data & Placement")
        Container(heimdall, "Heimdall", "Go", "Topology Publisher")
        Container(svalinn, "Svalinn", "PKI / Go", "Autoridade Certificadora")
        ContainerDb(meta, "bifrost-global-meta (YugabyteDB Global)", "YSQL", "Topology Store Global (Yggdrasil)")
        ContainerQueue(rabbit_global, "RabbitMQ Global", "AMQP", "Event Bus Global")
        ContainerDb(vault, "Vault", "KV / Transit", "Segredos e chaves")
        ContainerDb(minio, "MinIO Global", "S3-compatible", "Objetos globais (mapas, backups, artefatos)")
    }

    Rel(portal_user, portal, "Acessa", "HTTPS / OIDC")
    Rel(portal, bff, "REST/GraphQL", "HTTP")
    Rel(bff, sindri, "Gerencia Stamps", "gRPC")
    Rel(bff, vanir, "Consulta/atualiza Master Data", "gRPC")
    Rel(bff, heimdall, "Consulta Topologia", "gRPC/HTTPS")
    Rel(bff, svalinn, "Gestão de identidades/certificados", "gRPC")
    Rel(vanir, meta, "Persiste metadados globais", "YSQL")
    Rel(heimdall, minio, "Publica topology maps", "S3 API")
    Rel(sindri, rabbit_global, "Emite eventos globais", "AMQP")
    Rel(svalinn, vault, "Armazena segredos/keys", "Vault API")
```

Nessa topologia, o Yggdrasil utiliza o `bifrost-global-meta` como **Topology Store Global**, lendo metadados de topologia a partir do Yugabyte Global no Stamp‑MGMT para orquestrar o acesso aos Stamps regionais. Os serviços de dados locais continuam a operar em cada Stamp regional, mas toda a visão global do grafo de topologia fica ancorada no Stamp‑MGMT.


### 3.4 Topologia de Deployment (Kubernetes)

```mermaid
graph TB
    subgraph K8s_Cluster ["☁️ Kubernetes Cluster"]
        style K8s_Cluster fill:#fcfcfc,stroke:#666, color:#000

        subgraph Namespace_App ["Namespace: bifrost-app"]
            style Namespace_App fill:#e3f2fd,stroke:#2196f3, color:#000

            Ingress["🚪 Ingress Controller<br/>(LoadBalancer)"]
            Service["🔌 Service (ClusterIP)"]

            subgraph Deployment ["Deployment: bifrost-core"]
                Pod1["📦 Pod-1"]
                Pod2["📦 Pod-2"]
            end

            ConfigMap["📄 ConfigMap"]
            Secret["🔒 Secret"]
        end

        subgraph Namespace_Data ["Namespace: bifrost-data"]
            style Namespace_Data fill:#fff3e0,stroke:#ff9800, color:#000

            PVC["💾 PersistentVolumeClaim"]
            PV["💿 PersistentVolume"]
        end

        Ingress -- "Route /api" --> Service
        Service -- "Select Label" --> Pod1
        Service -- "Select Label" --> Pod2

        Pod1 -.-> ConfigMap
        Pod1 -.-> Secret

        Pod1 -- "Mount" --> PVC
        PVC -.-> PV
    end
```

Este fluxo demonstra uma transação completa em cenário de contingência. O Merchant pertence ao **Stamp A** (que está Offline), mas o SDK roteou para o **Stamp B** (Failover). O diagrama enfatiza a segurança mTLS e a capacidade de roteamento transversal.

```mermaid
sequenceDiagram
    autonumber
    participant Client as "📱 Cliente"
    participant WriteSvc as "️ Write Service"
    participant Yugabyte as "🐘 YugabyteDB"
    participant Rabbit as " RabbitMQ"
    participant Consumer as "⚙️ Consumer"
    participant Dragonfly as " Dragonfly"

    Note over Client, WriteSvc: Fluxo de Escrita (Command)
    Client->>WriteSvc: POST /entities (Payload)

    WriteSvc->>WriteSvc: Validate(Payload)

    WriteSvc->>Yugabyte: Insert(Entity)
    Yugabyte-->>WriteSvc: OK (ID)

    WriteSvc->>Rabbit: Publish("entity.created", ID)
    WriteSvc-->>Client: 201 Created

    par Async Processing
        Rabbit->>Consumer: Consume("entity.created")
        Consumer->>Dragonfly: Set(Key, Entity)
    end
    Note over Huginn, RemoteYB: Event Sourcing (Persistência)
    Huginn->>Ingress: PublishEvent(Type="AUTHORIZED", Payload={...})

    Note right of RemoteYB: Stamp B opera com Journal próprio (fresh).<br/>Home permanece offline até reconciliação.
    Ingress->>RemoteYB: INSERT INTO payment_journal (Tenant...)

    Huginn-->>SDK: 200 OK
```

> [!NOTE] > **Failover Consistente:** Durante failover, a Spare Cell grava no seu próprio Journal. O Home Stamp não é acessado enquanto indisponível; a convergência ocorre via CDC/compensação quando o Home volta.

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

<!-- ANEXO B: Fluxos e Sequence Diagrams -->

Esta seção descreve como a plataforma se comporta durante a execução de uma transação ("Dinâmica do Dado") e como os componentes interagem no tempo.

### 4.1 O Caminho do Dado (Data Routing Path)

Para eliminar a ambiguidade de "quem decide para onde vai a requisição", estabelecemos um modelo de dois estágios:

1.  **Muninn SDK (Cliente):** Decide qual **Célula** chamar com base no Mapa do Heimdall (Critério: Latência e Disponibilidade de Rede).
2.  **Yggdrasil Sidecar (Servidor):** Decide qual **Shard de Banco** chamar com base na Topologia Local (Critério: Data Locality e Particionamento).

```mermaid
flowchart LR
    SDK[📱 Muninn SDK] -- "1. Escolhe Célula" --> Ingress[🚪 Ingress UBC-01]
    Ingress --> Huginn[🐦 Huginn]
    Huginn -- "2. Localhost" --> YSidecar[🧭 Yggdrasil Sidecar]

    YSidecar -- "3. Consulta Topologia" --> Meta[🗺️ Local Meta Store]
    Meta -.->|"Tenant A -> Shard 5"| YSidecar

    YSidecar -- "4. Roteia Query" --> Shard5[("🐘 YB Shard 5")]
```

### 4.3 Fluxo de Leitura Otimizado (Query) ([ADR-BIFROST-11])

> [!NOTE] > **Cache Invalidation Strategy:** O cache (Dragonfly) é invalidado ou atualizado de forma reativa (Event-Driven). Quando um comando de escrita é processado com sucesso, um evento é publicado no RabbitMQ. Um consumidor dedicado (`CacheUpdater`) escuta esses eventos e atualiza a entrada correspondente no Dragonfly, garantindo que a leitura subsequente seja consistente.

```mermaid
sequenceDiagram
    autonumber
    participant Client as "📱 Cliente"
    participant ReadSvc as "📖 Read Service"
    participant Dragonfly as "🔴 Dragonfly"
    participant Yugabyte as "🐘 YugabyteDB"

    Note over Client, ReadSvc: Fluxo de Leitura (Query)
    Client->>ReadSvc: GET /entities/{id}

    ReadSvc->>Dragonfly: GET entity:{id}

    alt Cache Hit
        Dragonfly-->>ReadSvc: JSON Payload
    else Cache Miss
        Dragonfly-->>ReadSvc: (nil)
        ReadSvc->>Yugabyte: FindById({id})
        Yugabyte-->>ReadSvc: Entity Doc
        ReadSvc->>Dragonfly: SETEX entity:{id} 3600 Doc
    end

    ReadSvc-->>Client: 200 OK (JSON)
```

---

## 5. Resiliência e Continuidade

<!-- ANEXO C: SLOs e Garantias -->

A sobrevivência do sistema não é um acidente, mas uma característica arquitetural. A resiliência é definida por software, não apenas por redundância de hardware.

### 5.1 Survival Units (Unidades de Sobrevivência)

O conceito central de resiliência do Bifrost é a **Survival Unit**. Cada Célula (UBC) é desenhada para operar em isolamento total ("Island Mode"). Se o backbone de rede global for cortado, a célula ainda pode:

1.  **Ingerir:** Aceitar transações da rede local ou links dedicados.
2.  **Processar:** Aplicar regras de negócio que dependem apenas de dados cacheados (limites, fraude básica).
3.  **Persistir:** Bufferizar vendas em disco local criptografado (PVC) com garantia de durabilidade.

### 5.2 Stand-in Processing (SiP)

O **SiP** é o mecanismo de contingência gerenciado pelo Sidecar. Ele é ativado automaticamente quando a latência ou erros do banco de dados ultrapassam um threshold de segurança.

- **Trigger:** 3 erros consecutivos de I/O ou Latência P99 > 500ms.
- **Ação:** O Sidecar desvia a escrita do Banco para o Disco Local (PVC).
- **Retorno:** Um _Worker_ em background (Draining Process) monitora a saúde do banco e re-injeta as transações bufferizadas assim que o serviço é restabelecido.

### 5.3 Redução de Blast Radius (Contenção de Danos)

A arquitetura hierárquica garante matematicamente a limitação de impacto:

- **Falha de Célula (UBC):** Afeta ~1% dos tenants do Stamp. O Brokkr recria a célula em segundos.
- **Falha de Stamp:** Afeta uma fração da Região. O Muninn SDK (via Heimdall) redireciona o tráfego para os Stamps vizinhos (Failover).
- **Falha de Região:** Afeta apenas clientes daquela geografia. O Geo-Partitioning impede que uma falha nos EUA derrube o processamento no Brasil.

### 5.4 Circuit Breakers e Fallbacks

Protegemos o sistema contra falhas em cascata utilizando Circuit Breakers em todas as chamadas externas.

| Dependência            | Configuração (Threshold) | Fallback Strategy                                                        |
| :--------------------- | :----------------------- | :----------------------------------------------------------------------- |
| **YugabyteDB (Write)** | 5 erros / 10s            | **SiP (Stand-in Processing):** Gravação em disco local (PVC).            |
| **Dragonfly (Read)**   | 10 erros / 10s           | **Direct DB Access:** Consulta direta ao YugabyteDB (com rate limiting). |
| **RabbitMQ (Publish)** | 3 erros / 5s             | **Local Buffer:** Armazena evento em memória/disco para retry posterior. |

### 5.5 Consistência Eventual e Garantias

Em um sistema distribuído CQRS, a consistência entre a escrita (Command) e a leitura (Query) é eventual.

- **Delay Esperado:** < 500ms em condições normais de operação (99.9% dos casos).
- **Garantia:** **At-Least-Once Delivery**. Eventos nunca são perdidos, mas podem ser duplicados. O consumidor deve ser idempotente.
- **Monitoramento:** O SLI `replication_lag` dispara alertas se o delay exceder 5 segundos.

### 5.6 Disaster Recovery (DR)

- **RPO (Recovery Point Objective):** < 5 minutos (Snapshot de Disco + Replay de Logs).
- **RTO (Recovery Time Objective):** < 15 minutos (Provisionamento de novo Stamp via Sindri).
- **Estratégia:** **Active-Passive** para dados frios (Backup Object Storage - MinIO) e **Active-Active** para dados quentes (Yugabyte xCluster Replication).

### 5.7 SLIs/SLAs de Resiliência e Roteamento

| Dimensão                 | Meta / Threshold                                     | Observação                                                                      |
| :----------------------- | :--------------------------------------------------- | :------------------------------------------------------------------------------ |
| **Latência P99 (Auth)**  | < 200 ms (Home); < 350 ms (Spare)                    | Inclui hop CSLB; se P99 > 500 ms por 3 janelas → ativa SiP/failover.            |
| **Erro 5xx (Auth)**      | < 0.5% por célula                                    | Se > 1% por 5 min → gatilho de failover para Spare.                             |
| **SiP Trigger**          | `db_error_count > 3` ou `P99 DB > 500 ms`            | Desvia para PVC local; retorna `202 Accepted`.                                  |
| **Draining Rate**        | 10 req/s, batch 50                                   | Protege banco ao voltar do SiP.                                                 |
| **Failover TTL do Mapa** | CDN 60s; Cache local 24h (revalidação em background) | Garantia de descoberta mesmo sem controle-plane; Spare opera com journal fresh. |
| **RPO/RTO**              | RPO < 5m / RTO < 15m                                 | Sindri + xCluster.                                                              |

### 5.8 Fluxo de Failover entre Stamps (Hot Data Pinned)

```mermaid
flowchart LR
    SDK["Muninn SDK"]
    Home["Home Stamp / UBC-Home"]
    Spare["Spare Stamp / UBC-Spare"]
    JournalHome["Journal Home (Pinned)"]
    JournalSpare["Journal Spare (Fresh)"]
    Recon["CDC / Compensação"]

    SDK -- "CSLB Home First" --> Home
    SDK -- "Timeout ou 5xx" --> Spare
    Spare -- "Grava" --> JournalSpare
    Home -. "Offline" .- JournalHome
    JournalSpare -- "Reconcilia quando Home volta" --> Recon
    Recon -- "Aplica correções" --> JournalHome
```

### 5.9 Ciclo de Vida de Entidades (State Machine)

```mermaid
stateDiagram-v2
    [*] --> Created : POST /entities

    Created --> Active : Approve
    Active --> Updated : PUT /entities/{id}
    Updated --> Active : Validate

    Active --> SoftDeleted : DELETE /entities/{id}
    SoftDeleted --> Active : Restore

    SoftDeleted --> PurgedPermanently : TTL Expired
    PurgedPermanently --> [*]
```

---

## 6. Governança e Operação

A operação de uma plataforma multi-tenant exige controles rígidos para garantir que um cliente não afete a performance de outro e que o acesso seja seguro e auditável.

### Visão do Control Plane

```mermaid
flowchart LR
    Portal["bifrost-portal"]
    BFF["bifrost-console-bff"]
    Sindri["Sindri API"]
    Heimdall["Heimdall API"]
    Svalinn["Svalinn API"]
    Stamp["Stamps (UBCs, YB, Brokkr)"]
    Keycloak["Keycloak"]

    Portal -- "OIDC" --> Keycloak
    Portal -- "REST/GraphQL" --> BFF
    BFF -- "gRPC/REST" --> Sindri
    BFF -- "gRPC/REST" --> Heimdall
    BFF -- "gRPC/REST" --> Svalinn
    Sindri -- "Provisiona" --> Stamp
    Heimdall -- "Mapas" --> Stamp
    Svalinn -- "CRL/Certs" --> Stamp
```

### 6.1 Matriz de Autenticação (Zero Trust) ([ADR-BIFROST-10])

Implementamos uma segurança em camadas onde **Identidade é o Perímetro**. Não existem redes confiáveis; todas as conexões devem ser autenticadas mutuamente e criptografadas.

| Persona               | Método de Autenticação  | Provedor de Identidade | Contexto de Uso                                                                                                    |
| --------------------- | ----------------------- | ---------------------- | ------------------------------------------------------------------------------------------------------------------ |
| **Dispositivo (SDK)** | **mTLS (X.509)**        | **Svalinn**            | Transações financeiras, Bootstrapping inicial e Rotação de chaves. O certificado prova a posse física do hardware. |
| **Microserviço**      | **mTLS + SPIFFE**       | **Svalinn**            | Comunicação Leste-Oeste (Pod-to-Pod). Garante que apenas o Huginn possa falar com seu Sidecar.                     |
| **Operador Humano**   | **OIDC / Bearer Token** | **Keycloak**           | Acesso ao Portal Backoffice e Dashboards de Monitoramento. Sessões de curta duração.                               |
| **Admin Sistema**     | **Bastion / SSH Certs** | **Teleport**           | Acesso de emergência (Break-glass) à infraestrutura Kubernetes/Linux. Auditado com gravação de sessão.             |

#### 6.1.1 Especificação de Tokens e RBAC

- **Padrão:** OAuth 2.0 + JWT (JSON Web Tokens).
- **Algoritmo de Assinatura:** RS256 (Chaves rotacionadas a cada 24h).
- **Claims Obrigatórios:**
  - `iss`: Emissor (ex: `https://idp.bifrost.io`).
  - `sub`: Subject ID (User UUID ou Service ID).
  - `aud`: Audiência (ex: `bifrost-api`).
  - `exp`: Expiração (Max 1h para Access Token).
  - `roles`: Lista de papéis RBAC (ex: `merchant:admin`, `support:read`).

#### 6.1.2 Rate Limiting Policy

Proteção contra abuso e tráfego excessivo.

- **Algoritmo:** Token Bucket Distribuído (Dragonfly).
- **Limites Padrão:**
  - **Public API:** 100 req/s por IP.
  - **Merchant API:** 1000 req/s por Tenant ID.
  - **Internal (Yggdrasil Sidecar):** Sem limite (confia na backpressure do TCP).
- **Resposta:** HTTP 429 Too Many Requests + Header `Retry-After`.

#### Gestão de Segredos Estáticos

Para segredos que não podem ser geridos via mTLS (como API Keys de parceiros legados ou credenciais de banco de dados bootstrap), utilizamos uma abordagem de **Envelope Encryption**. Os segredos são armazenados no **HashiCorp Vault** ou como **Kubernetes Secrets** criptografados em repouso (KMS plugin). A injeção nos Pods ocorre via montagem de volume em memória (`tmpfs`), garantindo que segredos nunca toquem o disco ou fiquem expostos em variáveis de ambiente.

### 6.2 Governança de Tenants

Para evitar o efeito "Vizinho Barulhento" (Noisy Neighbor), aplicamos governança no nível da infraestrutura:

- **Resource Quotas:** Limites rígidos de IOPS de disco e ciclos de CPU impostos por Tenant no nível do banco de dados e do Kubernetes.
- **Query Governance:** O Yggdrasil Sidecar atua como um firewall de banco de dados, bloqueando queries não indexadas (Full Table Scans) antes que elas cheguem ao disco, protegendo a performance global.
- **Geo-Rebalancing:** Processo auditado de migração de dados. Se um Tenant muda de domicílio legal, o Control Plane orquestra a movimentação dos dados entre Shards Regionais sem downtime perceptível.

#### Fluxo de Onboarding de Tenant

O onboarding completo de um Tenant (Merchant) ocorre em três fases distintas: criação no backoffice, ativação do dispositivo e provisionamento de célula sob demanda.

##### Fase 1: Criação de Merchant (Backoffice)

```mermaid
sequenceDiagram
    autonumber
    participant Admin as "👤 Admin"
    participant Vanir as "👁 Vanir (Master Data)"
    participant Keycloak as "🔑 Keycloak"

    Admin->>Vanir: CreateMerchant(Region=BR)
    Vanir->>Vanir: Validate & Store Entity
    Vanir->>Keycloak: CreateActivationCode(MerchantID)
    Keycloak-->>Vanir: ActivationCode="ABC-123-XYZ"
    Vanir-->>Admin: Merchant Created (Code via Email/SMS)
```

##### Fase 2: Ativação de Dispositivo

```mermaid
sequenceDiagram
    autonumber
    participant User as "👤 Lojista"
    participant SDK as "📱 Muninn SDK"
    participant Svalinn as "🛡️ Svalinn"
    participant Keycloak as "🔑 Keycloak"
    participant Vanir as "👁 Vanir"
    participant Vault as "🔐 Vault"

    User->>SDK: Digita ActivationCode
    SDK->>SDK: GenerateKeyPair (Secure Enclave)
    SDK->>SDK: CreateCSR (Public Key)
    SDK->>Svalinn: POST /sign (CSR + ActivationCode)
    Svalinn->>Keycloak: ValidateCode()
    Keycloak-->>Svalinn: Valid (MerchantID="M-123")
    Svalinn->>Vanir: GetMerchantStatus(M-123)
    Vanir-->>Svalinn: Active
    Svalinn->>Vault: Sign Certificate (TTL=90d)
    Vault-->>Svalinn: Certificate X.509
    Svalinn-->>SDK: Certificate + Chain
    SDK->>SDK: Store in Keychain
```

##### Fase 3: Provisionamento de Célula (Just-in-Time)

```mermaid
sequenceDiagram
    autonumber
    participant SDK as "📱 Muninn SDK"
    participant Heimdall as "🦅 Heimdall"
    participant Ingress as "🚪 Gateway (UBC)"
    participant Brokkr as "🔨 Brokkr"
    participant Yggdrasil as "🌳 Yggdrasil"

    Note over SDK, Heimdall: Primeira Transação
    SDK->>Heimdall: GET /topology/M-123.json
    Heimdall-->>SDK: Topology Map (Stamp com capacidade)
    SDK->>Ingress: POST /authorize (mTLS)
    Ingress->>Ingress: Extract MerchantID from Certificate
    Ingress->>Brokkr: CheckCellExists(M-123)

    alt No Cell Exists
        Note over Brokkr: Provisionamento Sob Demanda
        Brokkr->>Brokkr: Mitose - Create Namespace
        Brokkr->>Yggdrasil: InitSchema(M-123)
        Yggdrasil->>Yggdrasil: Create Tables/Users
        Yggdrasil-->>Brokkr: Schema Ready
        Brokkr->>Heimdall: RegisterCell(UBC-ID)
        Heimdall->>Heimdall: Update Topology Map
    end

    Ingress-->>SDK: 200 OK (Transaction Processed)
```

> [!NOTE] > **Sindri vs Brokkr:** O Sindri provisiona Infrastructure Stamps (clusters globais), enquanto o Brokkr cria células (UBCs) localmente dentro de cada Stamp. O provisionamento de células ocorre sob demanda (primeira transação) ou via autoscaling (Mitose).

##### Visão Unificada: Onboarding com Rebuild/Purge Heimdall

```mermaid
sequenceDiagram
    autonumber
    participant Admin as "Admin"
    participant Vanir as "Vanir"
    participant Sindri as "Sindri"
    participant Brokkr as "Brokkr"
    participant Heimdall as "Heimdall Publisher"
    participant CDN as "CDN/Seed"

    Admin->>Vanir: CreateTenant
    Vanir->>Sindri: Publish MerchantCreated
    Sindri->>Brokkr: ProvisionCell + InitSchema
    Brokkr-->>Heimdall: CellUp(UBC)
    Vanir-->>Heimdall: HomeAssigned(Merchant->UBC)
    Heimdall->>Heimdall: Sign JSON + Upload MinIO
    Heimdall->>CDN: Purge /topology/{merchant}.json
    CDN-->>Admin: Map vN pronto para SDK
```

### 6.3 Estratégia de Deployment Zero-Downtime

A atualização da plataforma segue o princípio de que "o sistema nunca para".

- **Rolling Updates:** Utilizamos a estratégia nativa do Kubernetes com `maxUnavailable: 1` e `maxSurge: 25%`. Isso garante que sempre haja capacidade mínima para servir tráfego durante o deploy.
- **Pod Disruption Budgets (PDB):** Protegemos cargas de trabalho críticas (como o Huginn) contra despejos voluntários (ex: drain de nó para upgrade de cluster), garantindo que nunca menos de 80% das réplicas estejam disponíveis.
- **Schema Versioning:** Migrações de banco de dados são desacopladas do deploy de código. O banco deve ser sempre retrocompatível (Backward Compatible). Alterações destrutivas (DROP COLUMN) exigem um ciclo de 3 passos: (1) Código suporta ambas as versões, (2) Migração de dados, (3) Remoção do suporte à versão antiga.


#### 6.3.1 Exemplo: rollout do `bifrost-control-plane` (Stamp‑MGMT)

O conjunto de serviços do Plano de Controle Global é empacotado em um chart Helm independente chamado `bifrost-control-plane`, responsável pelo rollout coordenado no Stamp‑MGMT. Esse chart segue exatamente o mesmo padrão adotado para workloads críticas como o Huginn:

1. O chart `bifrost-control-plane` agrupa Sindri, Vanir, Heimdall, Svalinn, `bifrost-console-bff`, `bifrost-portal` e os Operators dos componentes stateful globais (YugabyteDB, RabbitMQ, MinIO, Vault e stack de observabilidade) executando no Stamp‑MGMT.
2. Cada `Deployment` definido no chart utiliza `strategy.type: RollingUpdate` com `maxUnavailable: 1` e `maxSurge: 25%`, além de possuir `PodDisruptionBudgets` dedicados (por exemplo, `minAvailable: 2`) para evitar perda de quorum durante upgrades e operações de manutenção.
3. O pipeline de CI/CD aplica o upgrade via `helm upgrade --install bifrost-control-plane ...`, respeitando o versionamento de schema dos bancos globais (migrações Yugabyte/MinIO) e garantindo compatibilidade retroativa com a versão anterior do código.
4. A janela de rollout é monitorada por SLIs específicos do Control Plane (latência do Heimdall, taxa de erro 5xx de Sindri/Vanir, disponibilidade do `bifrost-portal`). Qualquer degradação além dos limiares pré-definidos interrompe o rollout e aciona um `helm rollback`, mantendo o compromisso de zero-downtime também para o Plano de Controle.


---

## 7. Observabilidade e Telemetria

A observabilidade no Bifrost não é um "add-on", mas um requisito funcional de primeira classe (ADR-BIFROST-14). Adotamos o padrão **OpenTelemetry (OTel)** para unificar Tracing, Metrics e Logs.

```mermaid
flowchart LR
    subgraph Edge ["📱 Edge Device"]
        SDK["📦 Muninn SDK"]
    end

    subgraph Cluster ["☁️ Kubernetes Cluster"]
        Sidecar["🧭  Sidecar </br>(OTel Agent)"]
        Collector["🔌 OTel Collector (Gateway)"]
    end

    subgraph Backend ["📊 Observability Backend"]
        Prometheus[("🔥 Prometheus (Metrics)")]
        Thanos[("🌌 Thanos (Global View)")]
        Jaeger[("🕵️ Jaeger (Traces)")]
        Loki[("📝 Loki (Logs)")]
        Grafana[("📈 Grafana (Dashboards)")]
    end

    SDK -- "Trace Context (W3C)" --> Sidecar
    Sidecar -- "OTLP (gRPC)" --> Collector

    Collector -- "Remote Write" --> Prometheus
    Prometheus -- "Store API" --> Thanos
    Thanos --> Grafana
    Collector -- "OTLP" --> Jaeger
    Collector -- "Loki Push" --> Loki
```

### 7.1 Tracing Distribuído (W3C Trace Context)

Todos os componentes devem propagar o cabeçalho `traceparent` (W3C standard). Isso permite visualizar a jornada completa da transação, desde o SDK no celular do usuário, passando pelo Sidecar, até o commit no YugabyteDB.

- **Amostragem:** Head-based sampling adaptativo (100% para erros, 1% para sucesso).

### 7.2 Logs Estruturados

Logs são emitidos exclusivamente em formato **JSON** (ndjson) para ingestão eficiente.

- **Correlação:** Todo log deve conter os campos `trace_id` e `span_id` para permitir o "pulo" direto do Dashboard de Métricas para o Log exato do erro.
- **Padrão:** Nível (INFO/ERROR), Componente, Mensagem e Contexto (TenantID, MerchantID).

### 7.3 Métricas Douradas (RED Method)

Os Yggdrasil Sidecars expõem automaticamente métricas no formato Prometheus para cada serviço:

- **Rate:** Requisições por segundo (RPS).
- **Errors:** Taxa de erros (HTTP 5xx / gRPC Non-OK).
- **Duration:** Histograma de latência (P50, P90, P99).

### 7.4 Metas de Nível de Serviço (SLIs/SLOs)

Definimos objetivos claros para garantir a confiabilidade da plataforma.

| Categoria            | SLI (Indicador)                            | SLO (Objetivo) | Janela  | Error Budget |
| :------------------- | :----------------------------------------- | :------------- | :------ | :----------- |
| **Disponibilidade**  | Taxa de requisições com sucesso (2xx/5xx). | **99.9%**      | 30 dias | ~43 min/mês  |
| **Latência (Write)** | Tempo de resposta para Autorização (P99).  | **< 200ms**    | 5 min   | N/A          |
| **Latência (Read)**  | Tempo de resposta para Consulta (P95).     | **< 100ms**    | 5 min   | N/A          |
| **Consistência**     | Lag de replicação entre Regiões.           | **< 1s**       | 5 min   | N/A          |

---

## 8. Especificações de Interfaces (Contratos)

Adotamos a abordagem **"Schema-First"**. Os arquivos `.proto` (Protobuf) são a fonte única da verdade para todas as APIs internas e externas. Eles garantem tipagem forte, performance de serialização e geram automaticamente os clientes (SDKs) e servidores (Stubs), evitando divergências entre documentação e código.

### 8.1 Contrato Público SDK → Huginn (Gateway)

Define a estrutura de entrada de pagamentos. Note o uso de `pan_token` opaco para segurança (E2EE).

```protobuf
syntax = "proto3";
package bifrost.public.v1;

service PaymentGateway {
  // Autoriza uma transação financeira síncrona
  rpc Authorize (AuthorizeRequest) returns (AuthorizeResponse);

  // Confirma a captura financeira (pós-autorização)
  rpc Confirm   (ConfirmRequest)   returns (ConfirmResponse);

  // Cancela uma autorização não capturada ou estorna uma venda (Void)
  rpc Cancel    (CancelRequest)    returns (CancelResponse);
}

message AuthorizeRequest {
  string tenant_id = 1;
  string merchant_id = 2;
  string device_id = 3;
  string product = 4;      // Enum: CREDIT|DEBIT|VOUCHER
  string pan_token = 5;    // Blob E2EE (Criptografado na origem)
  double amount = 8;
  string idempotency_key = 9; // UUID v4 para retentativas seguras
}

message AuthorizeResponse {
  string payment_id = 1;
  bool approved = 2;
  string response_code = 3;   // ISO 8583 Response Code (ex: 00, 51)
  string processed_by_cell = 4; // Metadado de Debug
}
```

### 8.2 Contrato Discovery (SDK → Heimdall)

Define como o cliente descobre sua topologia de conexão.

```protobuf
syntax = "proto3";
package bifrost.discovery.v1;

service CellDiscovery {
  // Retorna o mapa de conexão assinado para o cliente
  rpc ResolveCell (ResolveCellRequest) returns (ResolveCellResponse);
}

message ResolveCellRequest {
  string merchant_id = 1;
  string region_hint = 2; // Ex: "br", "us" (ajuda na otimização)
}

message ResolveCellResponse {
  string huginn_base_url = 1; // Endpoint da Célula Principal
  repeated string spare_cells = 2; // Lista de Células de Contingência
  bytes signature = 3; // Assinatura digital do Heimdall (Anti-Tampering)
}
```

### 8.3 API de Gestão de Entidades (REST/OpenAPI)

Para operações de CRUD e Backoffice, utilizamos REST sobre HTTP/1.1 com especificações OpenAPI 3.1.

#### 8.3.1 Create Entity

`POST /api/v1/entities`

```yaml
summary: Cria uma nova entidade
requestBody:
  required: true
  content:
    application/json:
      schema:
        type: object
        required: [name, type]
        properties:
          name: { type: string, example: "Loja Central" }
          type:
            { type: string, enum: [MERCHANT, TERMINAL], example: "MERCHANT" }
          metadata: { type: object }
responses:
  "201":
    description: Created
    content:
      application/json:
        schema:
          $ref: "#/components/schemas/Entity"
  "400": { description: Bad Request }
```

#### 8.3.2 Update Entity

`PUT /api/v1/entities/{id}`

```yaml
summary: Atualiza uma entidade existente
parameters:
  - name: id
    in: path
    required: true
    schema: { type: string, format: uuid }
requestBody:
  required: true
  content:
    application/json:
      schema:
        $ref: "#/components/schemas/EntityInput"
responses:
  "200":
    description: Updated
    content:
      application/json:
        schema:
          $ref: "#/components/schemas/Entity"
  "404": { description: Not Found }
```

#### 8.3.3 Get Entity

`GET /api/v1/entities/{id}`

```yaml
summary: Busca uma entidade pelo ID
parameters:
  - name: id
    in: path
    required: true
    schema: { type: string, format: uuid }
responses:
  "200":
    description: OK
    content:
      application/json:
        schema:
          $ref: "#/components/schemas/Entity"
  "404": { description: Not Found }
```

#### 8.3.4 Search Entities

`GET /api/v1/search`

```yaml
summary: Busca entidades com filtros
parameters:
  - name: q
    in: query
    schema: { type: string }
    description: Termo de busca (Text Search)
  - name: page
    in: query
    schema: { type: integer, default: 1 }
responses:
  "200":
    description: OK
    content:
      application/json:
        schema:
          type: object
          properties:
            data:
              { type: array, items: { $ref: "#/components/schemas/Entity" } }
            total: { type: integer }
```

#### 8.3.5 Delete Entity

`DELETE /api/v1/entities/{id}`

```yaml
summary: Remove (Soft Delete) uma entidade
parameters:
  - name: id
    in: path
    required: true
    schema: { type: string, format: uuid }
responses:
  "204": { description: No Content }
  "404": { description: Not Found }
```

### 8.4 Matriz de Interfaces e SLAs

| Interface                          | Protocolo/Porta                     | Segurança                 | Timeout / Retry                   | Notas de Payload / Headers                             |
| :--------------------------------- | :---------------------------------- | :------------------------ | :-------------------------------- | :----------------------------------------------------- |
| SDK ↔ Ingress (UBC)                | HTTP/2 + Protobuf @ 443             | mTLS (Svalinn)            | 15s negócio; retries no SDK       | Headers: `x-failover-origin`; idempotency-key.         |
| Huginn ↔ Yggdrasil Sidecar         | gRPC v1 @ localhost:7443 [INFERIDO] | mTLS (SPIFFE) + JWT opc.  | 200ms; 3 retries (exponencial)    | `Authorize`, `GetContext`, `AppendEvent`.              |
| SDK ↔ Heimdall CDN/Seed            | HTTPS GET @ 443                     | Assinatura ECDSA P-256    | 3s (CDN) / 5s (Seed); jitter      | `Topology Map` com `integrity.signature`.              |
| Conectores ISO 8583 ↔ Adquirentes  | ISO8583/TCP @ 5000-5010 [INFERIDO]  | mTLS quando suportado     | 15s; 1 retry idempotente          | Mensagens 0100/0110, 0400/0410 (Blind Reversal).       |
| RabbitMQ (Eventos de Domínio)      | AMQP 0-9-1 topic @ 5671             | mTLS + usuário por célula | Ack manual; DLQ após 3 tentativas | `MerchantCreated`, `AuthorizedEvent`, `GhostReversed`. |
| Brokkr/Sindri ↔ Heimdall Publisher | gRPC/HTTPS @ 443                    | mTLS (SPIFFE)             | 5s; backoff exponencial           | `CellUp`, `HomeAssigned` para rebuild/purge mapa.      |

> [INFERIDO] indica parâmetros alinhados a padrões de mercado quando não explicitados em ADRs.

---

## 9. Dependências Explícitas

O Bifrost é um sistema distribuído complexo. Esta seção mapeia o grafo de dependências críticas para garantir que a ordem de inicialização (Boot Order) e os riscos de cascata sejam compreendidos.

| Componente     | Dependência           | Criticidade | Impacto da Falha                             | Mitigação                                                        |
| :------------- | :-------------------- | :---------- | :------------------------------------------- | :--------------------------------------------------------------- |
| **Huginn**     | **Yggdrasil Sidecar** | **Crítica** | Parada total de processamento (I/O).         | Circuit Breaker + Retry (não há fallback para falta de sidecar). |
| **Yggdrasil**  | **YugabyteDB**        | **Alta**    | Falha na persistência de dados quentes.      | **SiP (Stand-in Processing):** Buffer em disco local.            |
| **Muninn SDK** | **Heimdall**          | **Média**   | Falha na descoberta de topologia atualizada. | **Cache Local** (TTL longo) ou Seed DNS hardcoded.               |
| **Muninn SDK** | **Svalinn**           | **Alta**    | Falha na renovação de certificados mTLS.     | Uso de certificado atual até expiração (Grace Period).           |
| **Huginn**     | **Adquirentes**       | **Crítica** | Falha na autorização financeira externa.     | N/A (Falha de negócio). Retorno de erro amigável.                |

### Mapa Visual de Dependências (Bifrost)

```mermaid
flowchart LR
    Bifrost["Bifrost Platform"]
    Huginn["Huginn (Compute)"]
    Ygg["Yggdrasil Sidecar/Data"]
    Heimdall["Heimdall"]
    Muninn["Muninn SDK"]
    Svalinn["Svalinn PKI"]
    Sindri["Sindri (Global)"]
    Brokkr["Brokkr (Local)"]
    Rabbit["RabbitMQ"]

    Bifrost -- "Compute" --> Huginn
    Huginn -- "Data Plane" --> Ygg
    Huginn -- "Eventos" --> Rabbit
    Muninn -- "CSLB mTLS" --> Huginn
    Muninn -- "Mapas" --> Heimdall
    Muninn -- "Certs" --> Svalinn
    Heimdall -- "CellUp/HomeAssigned" --> Brokkr
    Brokkr -- "Provisiona UBC" --> Huginn
    Sindri -- "Provisiona Stamps" --> Brokkr
    Sindri -- "Coordena" --> Heimdall
    Svalinn -- "CRL/Chaves" --> Heimdall
    Bifrost -- "Governança" --> Sindri
```

---

## 10. Registros de Decisão Arquitetural (ADRs)

A arquitetura do Bifrost é resultado de escolhas deliberadas registradas formalmente. Abaixo, a relação das decisões estruturantes que fundamentam esta solução:

| ID                   | Título                             | Impacto neste Componente                                                                              |
| :------------------- | :--------------------------------- | :---------------------------------------------------------------------------------------------------- |
| **[ADR-BIFROST-01]** | **Arquitetura Locality-Aware**     | Define a estratégia global de roteamento e residência de dados por região.                            |
| **[ADR-BIFROST-02]** | **Arquitetura Celular (UBCs)**     | Estabelece o padrão de isolamento de falhas e unidades de sobrevivência em toda a plataforma.         |
| **[ADR-BIFROST-03]** | **Event Sourcing + CQRS**          | Define o paradigma fundamental de persistência e auditoria do sistema.                                |
| **[ADR-BIFROST-04]** | **YugabyteDB Global**              | Padroniza o banco distribuído único para garantir consistência e geo-partitioning.                    |
| **[ADR-BIFROST-05]** | **Consistência Híbrida (CP/AP)**   | Justifica o trade-off global entre latência (AP) e segurança financeira (CP).                         |
| **[ADR-BIFROST-06]** | **Otimização LSM (Append-Only)**   | Alinha a modelagem do Journal com a estrutura física do banco para maximizar throughput.              |
| **[ADR-BIFROST-07]** | **Everything on Kubernetes**       | Define K8s e StatefulSets como padrão para todas as cargas de trabalho, inclusive bancos.             |
| **[ADR-BIFROST-08]** | **Multi-Cloud Stamps**             | Define a estratégia de escala horizontal via Stamps para evitar lock-in e limitar blast radius.       |
| **[ADR-BIFROST-09]** | **Edge-First (CSLB)**              | Remove a dependência de Load Balancers centrais, movendo a decisão de roteamento para o SDK.          |
| **[ADR-BIFROST-10]** | **Separação de Segurança**         | Isola identidades de máquina (Svalinn/mTLS) de identidades humanas (Keycloak/OIDC).                   |
| **[ADR-BIFROST-11]** | **Cache em Camadas (L1/L2)**       | Define estratégia de cache multinível (Ristretto + Dragonfly) para otimizar leitura.                  |
| **[ADR-BIFROST-12]** | **Topologia de Dados Multi-Stamp** | Estabelece a regra de não replicar dados quentes entre Stamps, vital para o design de failover.       |
| **[ADR-BIFROST-13]** | **Abordagem Contract-First**       | Impõe o uso de gRPC/Protobuf como língua franca para integração entre todos os subsistemas.           |
| **[ADR-BIFROST-14]** | **Observabilidade Padrão**         | Define a stack OpenTelemetry como requisito transversal para todos os componentes.                    |
| **[ADR-BIFROST-17]** | **Go como Linguagem Padrão**       | Padroniza Go 1.22+ para alta performance e concorrência em todos os componentes de backend.           |
| **[ADR-BIFROST-18]** | **YugabyteDB Global**              | Define YugabyteDB como o banco de dados padrão para consistência forte e geo-distribuição.            |
| **[ADR-BIFROST-19]** | **RabbitMQ Messaging**             | Adota RabbitMQ para desacoplamento assíncrono e implementação de CQRS.                                |
| **[ADR-BIFROST-20]** | **Stand-in Processing (SiP)**      | Mecanismo de resiliência que permite processamento offline quando o banco de dados está indisponível. |
| **[ADR-BIFROST-21]** | **Migração para Dragonfly**        | Substituição do Redis por Dragonfly para ganho de performance e eficiência de hardware.               |