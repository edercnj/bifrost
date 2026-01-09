---
id: bifrost-platform
title: Bifrost
type: Solution-Architecture
version: 3.0.0 (Bifrost Chain Architecture)
compatibility:
  [
    "huginn-v3.0",
    "yggdrasil-v3.0",
    "muninn-v3.0",
    "vanir-v3.0",
    "svalinn-v3.0",
    "heimdall-v3.0",
    "sindri-v3.0",
    "brokkr-v3.0",
  ]
tech_stack:
  [
    "Kubernetes 1.29+",
    "Java 21",
    "Quarkus 3.x",
    "gRPC/Protobuf",
    "ISO8583",
    "YugabyteDB 2.20.x",
    "Dragonfly v1.x",
    "RabbitMQ 3.13.x",
    "HashiCorp Vault",
    "MinIO",
    "Keycloak",
  ]
domain: Payments-PaaS
owners: ["Bifrost Platform Team"]
status: Final
---

# 🌈 Bifrost

## Sumário

- [🌈 Bifrost](#-bifrost)
  - [Histórico de Versões](#histórico-de-versões)
  - [0. Glossário Ubíquo (Domain Dictionary)](#0-glossário-ubíquo-domain-dictionary)
  - [1. Sumário Executivo](#1-sumário-executivo)
  - [2. Stack Tecnológico](#2-stack-tecnológico)
    - [2.1 Componentes Globais & Ferramentas](#21-componentes-globais--ferramentas)
    - [2.2 Bibliotecas e SDKs Internos](#22-bibliotecas-e-sdks-internos)
    - [2.3 Estratégia de Computação ](#23-estratégia-de-computação-adr-bifrost-07)
    - [2.4 Configurações de Infraestrutura](#24-configurações-de-infraestrutura)
  - [3. Princípios e Arquitetura (Visão Estática)](#3-princípios-e-arquitetura-visão-estática)
    - [3.1 Drivers Arquiteturais](#31-drivers-arquiteturais)
    - [3.1.1 Otimização de Storage LSM ](#311-otimização-de-storage-lsm-adr-bifrost-06)
    - [3.2 Visão C4 (Contexto e Containers)](#32-visão-c4-contexto-e-containers)
    - [3.3 Topologia de Infraestrutura Física ](#33-topologia-de-infraestrutura-física-adr-bifrost-08)
    - [3.3.1 Origem do Nome — Stamp](#331-origem-do-nome--stamp)
    - [3.4 Topologia de Deployment (Kubernetes)](#34-topologia-de-deployment-kubernetes)
  - [4. Fluxos e Ciclos de Vida (Visão Dinâmica)](#4-fluxos-e-ciclos-de-vida-visão-dinâmica)
    - [4.1 O Caminho do Dado (Data Routing Path)](#41-o-caminho-do-dado-data-routing-path)
    - [4.2 Ciclo de Selagem de Bloco (Consenso PoA)](#42-ciclo-de-selagem-de-bloco-consenso-poa)
    - [4.3 Fluxo de Onboarding (Merchant + Device)](#43-fluxo-de-onboarding-merchant--device)
    - [4.4 Fluxo de Leitura Otimizado (Query) ](#44-fluxo-de-leitura-otimizado-query-adr-bifrost-11)
  - [5. Resiliência e Continuidade](#5-resiliência-e-continuidade)
    - [5.1 Survival Units (Unidades de Sobrevivência)](#51-survival-units-unidades-de-sobrevivência)
    - [5.2 Stand-in Processing (SiP)](#52-stand-in-processing-sip)
    - [5.3 Redução de Blast Radius](#53-redução-de-blast-radius)
    - [5.4 Circuit Breakers e Fallbacks](#54-circuit-breakers-e-fallbacks)
    - [5.5 Consistência Eventual e Garantias](#55-consistência-eventual-e-garantias)
    - [5.6 Disaster Recovery (DR)](#56-disaster-recovery-dr)
    - [5.7 SLIs/SLAs de Resiliência e Roteamento](#57-slisslas-de-resiliência-e-roteamento)
    - [5.8 Failover entre Stamps (Hot Data Pinned)](#58-failover-entre-stamps-hot-data-pinned)
    - [5.9 Ciclo de Vida de Entidades (State Machine)](#59-ciclo-de-vida-de-entidades-state-machine)
  - [6. Governança e Operação](#6-governança-e-operação)
    - [6.0 Visão do Control Plane Global (Stamp‑MGMT)](#60-visão-do-control-plane-global-stampmgmt)
    - [6.1 Matriz de Autenticação (Zero Trust) ](#61-matriz-de-autenticação-zero-trust-adr-bifrost-10)
    - [6.2 Governança de Tenants](#62-governança-de-tenants)
    - [6.3 Estratégia de Deployment Zero-Downtime](#63-estratégia-de-deployment-zero-downtime)
  - [7. Observabilidade e Telemetria](#7-observabilidade-e-telemetria)
    - [7.1 Tracing Distribuído (W3C Trace Context)](#71-tracing-distribuído-w3c-trace-context)
    - [7.2 Logs Estruturados](#72-logs-estruturados)
    - [7.3 Métricas Douradas (RED Method)](#73-métricas-douradas-red-method)
    - [7.4 Metas de Nível de Serviço (SLIs/SLOs)](#74-metas-de-nível-de-serviço-slisslos)
  - [8. Especificações de Interfaces (Contratos)](#8-especificações-de-interfaces-contratos)
    - [8.1 Contrato Público SDK → Huginn (Gateway)](#81-contrato-público-sdk--huginn-gateway)
    - [8.2 Contrato Discovery (SDK → Heimdall)](#82-contrato-discovery-sdk--heimdall)
    - [8.3 APIs de Gestão (REST/OpenAPI/GraphQL)](#83-apis-de-gestão-restopenapigraphql)
    - [8.4 Matriz de Interfaces e SLAs](#84-matriz-de-interfaces-e-slas)
  - [9. Dependências Explícitas](#9-dependências-explícitas)
    - [9.1 Mapa Visual de Dependências (Bifrost)](#91-mapa-visual-de-dependências-bifrost)
  - [10. Registros de Decisão Arquitetural (ADRs)](#10-registros-de-decisão-arquitetural-adrs)

**Tipo:** Documento de Arquitetura de Solução (SAD)  
**Versão:** 3.0.0 (Bifrost Chain Architecture)  
**Status:** Final

---

## Histórico de Versões

| Versão | Data       | Autor                 | Descrição                                                                                                                                                                      |
| ------ | ---------- | --------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 3.0.0  | 2026-01-09 | Architecture Team     | Evolução para **Bifrost Chain Architecture**. Introdução de Consenso PoA (Svalinn/Yggdrasil) e consistência baseada em provas criptográficas.                                  |
| 2.4.0  | 2025-12-03 | Technical Writer (AI) | Introdução do conceito de **Stamp‑MGMT** como Control Plane Global único. Alinhamento de Bifrost com Sindri, Vanir, Yggdrasil, Heimdall e Svalinn para modelo Kubernetes‑only. |
| 2.3.0  | 2025-11-28 | Technical Writer (AI) | Migração de Redis para Dragonfly (Cache L2). Atualização de diagramas e inclusão de (Cache L2).                                                                                |
| 2.2.0  | 2025-11-28 | Technical Writer (AI) | Correções de inconsistência arquitetural (Audit V2). Atualização para Go 1.22. Remoção de Memcached. Atualização do fluxo de Onboarding via Vanir.                             |
| 2.1.0  | 2025-11-27 | Bifrost Architect     | Refatoração completa para o Golden Template. Adição de ADRs 01-14. Inclusão de analogia mitológica. Preservação de diagramas C4 e contratos Protobuf.                          |

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                 | Definição                                                                                                                                                                                                                                                                                                 |
| --------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Bifrost**           | Plataforma global de _Payments-as-Infrastructure_ multi-tenant. O sistema como um todo.                                                                                                                                                                                                                   |
| **Huginn**            | O "Cérebro". Unidade computacional (Compute Shard) stateless onde roda a lógica de domínio e regras de negócio.                                                                                                                                                                                           |
| **Muninn**            | O "Mensageiro". SDK inteligente que roda no dispositivo do cliente, responsável por coleta de dados, roteamento (CSLB) e verificação de provas Merkle.                                                                                                                                                    |
| **Yggdrasil**         | A "Árvore da Vida". Ledger distribuído e imutável. Mantém o **Bifrost Chain** (blockchain privada) e orquestra a sincronia de dados via provas criptográficas.                                                                                                                                            |
| **Heimdall**          | O "Vigia". Serviço de descoberta que entrega o mapa de topologia para os clientes saberem onde conectar. Publica arquivos JSON em MinIO Global (Stamp‑MGMT), opcionalmente cacheados via CDN.                                                                                                             |
| **Sindri**            | O "Arquiteto". Operador Global que provisiona **Infrastructure Stamps** (Stamps Kubernetes + DB + VPC) quando a capacidade regional se esgota.                                                                                                                                                            |
| **Brokkr**            | O "Ferreiro". Operador Local (por Stamp) que gerencia o ciclo de vida lógico das Células (Cells) dentro de um Stamp.                                                                                                                                                                                      |
| **Vanir**             | O "Vidente". Hub Global de Master Data e Placement. Fonte única de verdade para dados cadastrais (Merchants, Devices) e regras de alocação (Home Stamp).                                                                                                                                                  |
| **Stamp**             | Unidade física padrão composta por 1 Stamp Kubernetes, 1 Stamp de Dados YugabyteDB e 1 VPC, localizada em uma região específica. Representa o bloco fundamental de infraestrutura do Bifrost, definindo isolamento físico, blast radius e limites de escala horizontal. Cada região pode conter N Stamps. |
| **Stamp‑MGMT**        | Stamp especial dedicado ao **Control Plane Global**, seguindo o mesmo modelo físico de um Stamp (Kubernetes + Yugabyte + VPC), mas onde residem os componentes globais stateful: Vanir, Yggdrasil Topology Store, Sindri, Heimdall Origin, Svalinn, MinIO Global, RabbitMQ Global e observabilidade.      |
| **Survival Unit**     | Conceito arquitetural onde cada Cell é capaz de sobreviver sozinha (modo offline) mesmo se desconectada do resto do mundo.                                                                                                                                                                                |
| **Yggdrasil Sidecar** | Proxy de dados (Data Plane) acoplado ao Pod do Huginn. Resolve cache L1, mTLS com DB, localização de dados (topologia) e bufferização (SiP).                                                                                                                                                              |
| **Geo-Partitioning**  | Estratégia de fixar dados fisicamente em regiões geográficas específicas (ex: dados BR no Brasil) para conformidade e baixa latência.                                                                                                                                                                     |
| **Locality-Aware**    | Capacidade do sistema de reconhecer a origem da chamada e roteá-la para a infraestrutura física mais próxima dos dados.                                                                                                                                                                                   |
| **CQRS**              | _Command Query Responsibility Segregation_. Padrão que separa a via de escrita (rápida, append-only) da via de leitura (projeções otimizadas).                                                                                                                                                            |
| **Event Sourcing**    | Paradigma onde o estado não é guardado em forma agregada, mas sim derivado de um histórico imutável de eventos (_Event Journal_).                                                                                                                                                                         |
| **SiP**               | _Stand-in Processing_. Modo de contingência onde transações são aceitas e bufferizadas localmente (disco) quando o banco distribuído está indisponível.                                                                                                                                                   |
| **Anycast**           | Metodologia de rede onde um único IP global roteia o tráfego automaticamente para o data center mais próximo do usuário.                                                                                                                                                                                  |
| **Entity**            | Objeto de domínio persistido (ex: Merchant, Terminal). Possui identidade única e ciclo de vida gerenciado.                                                                                                                                                                                                |
| **Command**           | Intenção de mudança de estado (ex: `CreateMerchant`). Operação de escrita, síncrona ou assíncrona.                                                                                                                                                                                                        |
| **Query**             | Pedido de leitura de dados (ex: `GetMerchant`). Operação idempotente, servida por projeções ou cache.                                                                                                                                                                                                     |
| **Projection**        | Visão desnormalizada e otimizada para leitura de uma ou mais entidades, atualizada via eventos.                                                                                                                                                                                                           |
| **Event**             | Fato imutável ocorrido no passado (ex: `MerchantCreated`). Gatilho para reações no sistema.                                                                                                                                                                                                               |
| **Epoch**             | Janela de tempo determinística (ex: 1 hora) onde um conjunto fixo de validadores é autorizado a assinar blocos.                                                                                                                                                                                           |
| **Validator ID**      | Identidade criptográfica (X.509 SVID) emitida pelo Svalinn que autoriza um Sidecar a atuar como Proposer na rede.                                                                                                                                                                                         |
| **Merkle Root**       | Hash raiz de uma Merkle Tree que resume criptograficamente um lote de transações (Bloco), permitindo verificação leve de inclusão.                                                                                                                                                                        |

---

## 1. Sumário Executivo

O **Bifrost** é uma plataforma global de _Payments-as-Infrastructure_, desenhada sob uma **Arquitetura Celular Bio‑Inspirada**.

Na mitologia nórdica, Bifrost é a ponte arco‑íris que conecta Midgard (Terra) a Asgard (Reino dos Deuses). Analogamente, esta plataforma é a ponte segura e resiliente que conecta o mundo físico dos pagamentos (Lojistas / Portadores) ao mundo digital do processamento financeiro (Bancos / Adquirentes).

Diferente de gateways monolíticos ou topologias de microsserviços centradas em grandes load balancers, o Bifrost opera como um organismo descentralizado, onde:

- a **inteligência de roteamento** é empurrada para a borda (Muninn + Heimdall),
- a **memória de dados** é imutável e verificável (Yggdrasil Chain),
- a **infraestrutura física** se auto‑organiza em Stamps (Sindri + Brokkr),
- e a **segurança** é garantida por consenso e identidade (Svalinn PoA).

A solução entrega infraestrutura lógica dedicada (Single‑Tenant Logic) sobre um substrato físico compartilhado (Multi‑Tenant Physical), alicerçada em quatro pilares:

1. **Inteligência na Borda (Edge‑First) **  
   Eliminamos Load Balancers centralizados como SPOF. O roteamento é resolvido no dispositivo pelo **Muninn SDK** (CSLB), guiado por mapas estáticos assinados do **Heimdall**. Isso remove gargalos de rede e reduz o tempo do primeiro salto.

2. **Gravidade de Dados (Locality‑Aware)**  
   Adotamos o paradigma _Bring Compute to Data_. O processamento ocorre fisicamente na região de domicílio do Merchant (Home Stamp), garantindo latência sub‑200ms e conformidade nativa com leis de residência de dados (LGPD/GDPR).

3. **Sobrevivência Autônoma (Survival Units)**  
   Cada Cell é desenhada para processar vendas localmente (Offline/SiP) mesmo desconectada do backbone global, maximizando disponibilidade (AP) em cenários de partição de rede.

4. **Infraestrutura Orgânica**  
   O sistema escala via mitose em dois níveis: Cells (geridas pelo **Brokkr**) e Stamps (Stamps físicos, forjados pelo **Sindri**). A decisão de criar novos Stamps considera métricas agregadas via Thanos/Prometheus no Stamp‑MGMT.

### 1.1 Component Index (Documentação Detalhada)

Para documentação técnica detalhada de cada componente, consulte os documentos individuais:

| Componente       | Domínio        | Responsabilidade                                         | Documentação                                      |
| :--------------- | :------------- | :------------------------------------------------------- | :------------------------------------------------ |
| 🐦 **Huginn**    | Payments Core  | Orquestrador de transações e executor de Smart Contracts | [Huginn.md](../../Huginn/docs/Huginn.md)          |
| 🌳 **Yggdrasil** | Data Plane     | Plataforma de dados unificada com Merkle proofs          | [Yggdrasil.md](../../Yggdrasil/docs/Yggdrasil.md) |
| 📱 **Muninn**    | Client SDK     | SDK para terminais e dispositivos móveis                 | [Muninn.md](../../Muninn/docs/Muninn.md)          |
| 👁 **Vanir**      | Control Plane  | Oracle e Master Data Hub                                 | [Vanir.md](../../Vanir/docs/Vanir.md)             |
| 🛡️ **Svalinn**   | Security       | PKI, mTLS e Autoridade de Consenso (PoA)                 | [Svalinn.md](../../Svalinn/docs/Svalinn.md)       |
| 👁‍🗨 **Heimdall** | Discovery      | Serviço de descoberta e distribuição de topologia        | [Heimdall.md](../../Heimdall/docs/Heimdall.md)    |
| 🔥 **Sindri**    | Infrastructure | Provisionador de Stamps (IaC)                            | [Sindri.md](../../Sindri/docs/Sindri.md)          |
| ⚒️ **Brokkr**    | Infrastructure | Kubernetes Operator para gestão de Cells                 | [Brokkr.md](../../Brokkr/docs/Brokkr.md)          |
| ⚗️ **Mimir**     | Control Plane  | Payment Protocol Center (EMV, BIN, CAPK)                 | [Mimir.md](../../Mimir/docs/Mimir.md)             |
| ⚖️ **Forseti**   | Data Plane     | Financial Settlement Engine                              | [Forseti.md](../../Forseti/docs/Forseti.md)       |

> [!TIP]
> Cada documento de componente segue o **Golden Template** com seções padronizadas: Glossário, Sumário Executivo, Stack, Arquitetura, Fluxos, Resiliência, Governança, Observabilidade, Interfaces, Dependências e ADRs.

---

## 2. Stack Tecnológico

A plataforma adota uma estratégia **polyglot controlada**, priorizando tecnologias Cloud‑Native, Open Source e **_Everything on Kubernetes_**.

| Domínio           | Componente                  | Tecnologia / Padrão                               | Justificativa Arquitetural                                                                                                                                               |
| :---------------- | :-------------------------- | :------------------------------------------------ | :----------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Client & Edge** | **Muninn SDK**              | Kotlin, Swift, C++, Node.js, Go                   | Cobertura de PoA, Mobile e Backend. SDK é "burro" em regras, mas "inteligente" em roteamento e resiliência.                                                              |
|                   | **Discovery**               | Heimdall Origin (MinIO/Stamp‑MGMT) + CDN opcional | Mapas estáticos JSON servidos a partir do Stamp‑MGMT; CDN é camada de cache, não dependência obrigatória.                                                                |
| **Compute**       | **Runtime**                 | Java 21 / Quarkus 3.x                             | Runtime para serviços core (Huginn, Yggdrasil Sidecar, Heimdall Publisher, Vanir, Mimir, Forseti, Svalinn). Operators (Brokkr, Sindri Controller) permanecem em Go 1.22. |
|                   | **Orquestração**            | Kubernetes 1.29.x                                 | Plano de computação universal, incluindo cargas stateful via Operators + StatefulSets.                                                                                   |
|                   | **Protocolos Internos**     | gRPC + Protobuf                                   | Eficiência binária, contratos fortes e suporte a streaming.                                                                                                              |
|                   | **Protocolos Legado**       | ISO 8583 (1987) / TCP                             | Compatibilidade bancária com adquirentes tradicionais.                                                                                                                   |
| **Data Plane**    | **Banco Distribuído**       | YugabyteDB 2.20.x (YSQL, LSM‑Tree)                | _Geo‑scale_, SQL distribuído para dados transacionais quentes e configuracionais.                                                                                        |
|                   | **Data Mesh / Topologia**   | Yggdrasil Core + Yggdrasil Sidecar                | Orquestra roteamento de queries e topologia de dados; Sidecar implementa cache L1 e SiP.                                                                                 |
|                   | **Master Data & Placement** | Vanir (Java 21 / Quarkus + Yugabyte Global + RabbitMQ Global) | Fonte de verdade para Merchants/Devices. Escreve apenas no Stamp‑MGMT e replica para Stamps via Event Bus.                                                               |
|                   | **Cache L2**                | Dragonfly v1.x (multi‑threaded)                   | Proteção de DB e camada de projeção de leitura, substituindo Redis.                                                                                                      |
|                   | **Event Bus**               | RabbitMQ 3.13.x                                   | Mensageria assíncrona para eventos de domínio, replicação de catálogo e integração entre planos.                                                                         |
| **Infra & Ops**   | **Automation Global**       | Sindri + Crossplane + CAPI                        | Provisionamento de Stamps multi‑cloud a partir do Stamp‑MGMT.                                                                                                            |
|                   | **Automation Local**        | Brokkr (Operator)                                 | Gestão de Cells dentro de cada Stamp.                                                                                                                                    |
| **Security**      | **PKI & mTLS**              | Svalinn + Vault + cert‑manager + SPIFFE/SPIRE     | Identidade criptográfica para dispositivos (Muninn) e workloads (Huginn/Sidecars).                                                                                       |
|                   | **Auth Humana**             | Keycloak                                          | Gestão de operadores, backoffice e Portal via OIDC.                                                                                                                      |
|                   | **Object Storage**          | MinIO (Stamp‑MGMT)                                | Armazenamento S3‑compatível para Topology Maps, CRLs, artefatos do Sindri e backups.                                                                                     |
| **Observability** | **Stack Global**            | Prometheus, Thanos, Loki, Tempo/Jaeger            | Telemetria unificada com retenção e consulta global via Stamp‑MGMT.                                                                                                      |

> **Dev/CI:** serviços que dependem de APIs AWS (ex.: S3, STS) devem usar **LocalStack** como backend simulado, conforme . Em **staging/prod**, todos os componentes globais utilizam apenas recursos Kubernetes‑native no Stamp‑MGMT (Yugabyte, MinIO, Vault).

### 2.1 Componentes Globais & Ferramentas

| Nome Técnico          | Tipo              | Stack           | Responsabilidade                                                                                                                                    |
| :-------------------- | :---------------- | :-------------- | :-------------------------------------------------------------------------------------------------------------------------------------------------- |
| `bifrost-cli`         | CLI               | Go              | Ferramenta de linha de comando para SREs/Plataforma. Orquestra Sindri, Heimdall, Svalinn e Yggdrasil a partir do Stamp‑MGMT.                        |
| `bifrost-console-bff` | Service (BFF)     | Go / Node.js    | Backend do Portal Bifrost. Agrega APIs de Sindri, Vanir, Heimdall, Svalinn e Yggdrasil.                                                             |
| `bifrost-portal`      | Frontend          | React / Next.js | Console Web unificado para visão de Stamps, Cells, Merchants, capacidade regional, segurança e saúde global.                                        |
| `bifrost-global-meta` | Database Lógico   | YugabyteDB      | Conjunto de schemas globais executados no Stamp‑MGMT: Vanir, Yggdrasil Topology Store, Sindri leases, Svalinn Audit, Heimdall metadata.             |
| `sindri-state-store`  | State Store Infra | Yugabyte/MinIO  | Backend de estado do Sindri (Terraform/Crossplane) rodando como workloads Kubernetes no Stamp‑MGMT; sem dependência de S3 gerenciado pelo provedor. |

### 2.2 Bibliotecas e SDKs Internos

| Nome da Lib         | Linguagem | Propósito                                                                                                    |
| :------------------ | :-------- | :----------------------------------------------------------------------------------------------------------- |
| `bifrost-go-common` | Go        | Logging (Zap), tracing (OTEL), métricas (Prometheus) e interceptors gRPC padrão.                             |
| `bifrost-proto`     | Protobuf  | Repositório central de contratos `.proto` de toda a plataforma (Huginn, Muninn, Heimdall, Vanir, Yggdrasil). |

### 2.3 Estratégia de Computação

A estratégia oficial é **"Everything on Kubernetes"**, aplicada de forma consistente:

- todo serviço global roda em **Pods** no Stamp‑MGMT (incluindo bancos, filas, object storage e Vault),
- todos os Stamps regionais são clusters Kubernetes geridos via **Stamp API**,
- qualquer dependência externa (cloud provider) é encapsulada via **Operators** ou Crossplane.

Cargas stateful críticas (Yugabyte, RabbitMQ, MinIO, Vault) são executadas como **StatefulSets** com **Local PV** ou storage de alta performance, gerenciadas por Operators. O Stamp é tratado como um "computador único" com self‑healing.

### 2.4 Configurações de Infraestrutura

| Componente     | Parâmetro                | Valor / Política         | Justificativa                                                   |
| :------------- | :----------------------- | :----------------------- | :-------------------------------------------------------------- |
| **Dragonfly**  | `cache_mode`             | `true` (LRU)             | Evita OOM eliminando chaves menos usadas.                       |
|                | `default-ttl`            | `3600s`                  | Evita _stale data_ indefinidamente.                             |
| **YugabyteDB** | `ysql_enable_packed_row` | `true`                   | Otimização de storage para tabelas com muitas colunas.          |
|                | `ysql_max_connections`   | `2000`                   | Limite de conexões por TServer, orquestrado pelos Sidecars.     |
| **RabbitMQ**   | `exchange_type`          | `topic`                  | Roteamento flexível de eventos (`payment.authorized.br`, etc.). |
|                | `dlq_policy`             | `x-dead-letter-exchange` | Mensagens falhas após N tentativas vão para DLQ.                |

---

## 3. Princípios e Arquitetura (Visão Estática)

### 3.1 Drivers Arquiteturais

1. **Locality‑Aware (Geo‑Partitioning)**  
   O tráfego de entrada é roteado para a região onde os dados residem. Não há transações síncronas intercontinentais.

2. **CQRS & Event Sourcing**  
   Escrita sempre _append‑only_ em Journal sequencial (`payment_events`). O estado atual é uma projeção reconstruída.

3. **Universal Compute Plane (Kubernetes)**  
   Nenhum componente crítico depende de bancos ou filas gerenciadas externos. Tudo é orquestrado via Kubernetes (Stamps + Stamp‑MGMT).

### 3.1.1 Otimização de Storage LSM

O modelo de persistência alinha **Event Sourcing** com a estrutura **LSM‑Tree** do YugabyteDB:

- eventos são gravados como inserts imutáveis (sem UPDATE destrutivo),
- correções são eventos compensatórios (`PaymentReversed`, `MerchantSuspended`),
- compactações de LSM são otimizadas para escrita sequencial.

#### Fluxo Lógico de Escrita e Projeção

```mermaid
flowchart TD
    classDef compute fill:#fff,stroke:#333,stroke-width:2px,color:#000
    classDef storage fill:#f3e5f5,stroke:#7b1fa2,stroke-width:2px,color:#000
    classDef note fill:#fff9c4,stroke:#fbc02d,color:#000

    subgraph Write_Side ["Write Side"]
        direction TB
        style Write_Side fill:#ffebee,stroke:#d32f2f,color:#000
        Huginn[🐦 Huginn Orchestrator]:::compute -->|1. Gera Evento| YSidecar[🧭 Yggdrasil Sidecar]:::compute
        YSidecar -->|2. Append Only| Journal[(🐘 YugabyteDB<br/>Table: payment_events)]:::storage
    end

    subgraph Read_Side ["Read Side (Projeção Async)"]
        direction TB
        style Read_Side fill:#e3f2fd,stroke:#1976d2,color:#000
        Journal -.->|CDC / Stream| Projector[🎥 Projector Service]:::compute
        Projector -->|Upsert State| ReadDB[(🔴 Dragonfly L2 Cache<br/>+ Projeções)]:::storage
        YSidecar -->|Cache L1| L1_Cache[🧠 RAM Sidecar]
    end

    NoteNode["Read-Your-Own-Writes:<br/>Sidecar atualiza L1 imediatamente após o append."]:::note
    YSidecar -.- NoteNode
```

### 3.2 Visão C4 (Contexto e Containers)

#### 3.2.1 Diagrama de Contexto (Nível 1)

```mermaid
C4Context
    title Diagrama de Contexto - Plataforma Bifrost

    Person(shopper, "Portador do Cartão", "Cliente final")
    Person(merchant, "Lojista / Merchant", "Cliente da plataforma")

    System_Boundary(bifrost_boundary, "Bifrost Payment Platform") {

        System(bifrost, "Bifrost Core", "Huginn + Yggdrasil Sidecars + Vanir + Sindri + Svalinn + Heimdall.")
    }

    System_Ext(idp, "Keycloak (IDP)", "Gestão de Acesso Humano")
    System_Ext(acquirer, "Adquirentes", "Cielo, Rede, Stone, etc.")

    Rel(shopper, bifrost, "Pagamento", "NFC/Chip/Online")
    Rel(merchant, idp, "Portal / Backoffice", "OIDC / Browser")
    Rel(bifrost, acquirer, "Autorização / Captura", "ISO 8583 / APIs")
```

#### 3.2.2 Diagrama de Containers Multiregional

```mermaid
C4Container
    title Diagrama de Containers - Bifrost (Stamp Único)

    Person(sdk, "Muninn SDK", "Cliente com CSLB")

    System_Boundary(stamp, "Infrastructure Stamp (Região)") {
        Container(gateway, "Ingress / Cell Gateway", "Envoy/gRPC", "Termina mTLS e encaminha para Huginn")
        Container(huginn, "Huginn", "Go/gRPC", "Orquestração de pagamentos; stateless")
        Container(sidecar, "Yggdrasil Sidecar", "Go/gRPC", "Data Plane local; cache L1; SiP buffer")
        ContainerDb(dragonfly, "Dragonfly", "In‑Memory/On‑Disk", "Cache L2 e projeções")
        ContainerDb(yugabyte, "YugabyteDB Regional", "YSQL", "Journal / Event Store")
        ContainerQueue(rabbit, "RabbitMQ Regional (Opcional)", "AMQP", "Filas locais / integração intra‑Stamp")

        Rel(gateway, huginn, "Roteia", "gRPC")
        Rel(huginn, sidecar, "I/O de Dados", "gRPC localhost")
        Rel(sidecar, yugabyte, "Read/Write", "YSQL Smart Routing")
        Rel(sidecar, dragonfly, "Read/Cache", "RESP")
        Rel(huginn, rabbit, "Publica eventos locais", "AMQP")
    }

    Rel(sdk, gateway, "Transações mTLS", "HTTP/2 + Protobuf")
```

### 3.3 Topologia de Infraestrutura Física

Topologia em "camadas concêntricas":

1. **Nível 1 – Borda (Edge)**

   - Muninn SDK, Heimdall (CDN/Seed Nodes), CRL de Svalinn em cache, WAF Global.
   - Foco em latência, proteção e resiliência de bootstrapping.

2. **Nível 2 – Control Plane Global (Stamp‑MGMT)**

   - Vanir, Sindri, Heimdall Publisher + Origin, Yggdrasil Topology Store, Svalinn, MinIO Global, RabbitMQ Global, Observabilidade Global.
   - Otimizado para **Consistência (CP)** e governança.

3. **Nível 3 – Regional Infrastructure Stamps**
   - Vários Stamps por região: cada um com Brokkr, Huginn, Sidecars, Dragonfly, YugabyteDB, Keycloak local (opcional) e stack de observabilidade local.
   - Otimizados para **Disponibilidade (AP)** e baixa latência.

```mermaid
graph TB
    subgraph Client_Layer ["📱 Nível 1: Borda"]
        SDK["📦 Muninn SDK"]
        WAF["🛡️ WAF / CDN / Seed Nodes"]
    end

    subgraph Global_CP ["🌍 Nível 2: Stamp‑MGMT (Control Plane)"]
        Sindri["🔥 Sindri"]
        Vanir["👁 Vanir"]
        Heimdall["🦅 Heimdall Origin/Publisher"]
        Ygg["🌳 Yggdrasil Topology Store"]
        Svalinn["🛡️ Svalinn"]
        MinIO["💾 MinIO Global"]
        RMQG["📨 RabbitMQ Global"]
    end

    subgraph Stamps ["🏗️ Nível 3: Regional Stamps"]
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

    Ygg --> StampA
    Ygg --> StampB
```

### 3.3.1 Origem do Nome — Stamp

**Stamp** é a "unidade física de impressão" da plataforma — um bloco repetível contendo:

- 1 Stamp Kubernetes,
- 1 Stamp YugabyteDB,
- 1 VPC isolada,
- e um conjunto mínimo de _base apps_ (Brokkr, Ingress, observabilidade local).

Stamps podem ser criados, drenados e destruídos **atomicamente** pelo Sindri, permitindo rotação de versão de cluster (_Cluster Blue/Green_) sem expor os tenants à complexidade de infraestrutura.

### 3.4 Topologia de Deployment (Kubernetes)

- Cada Stamp possui um namespace administrativo (`bifrost-system`) com Brokkr, Ingress, Sidecars base, observabilidade local e agentes de segurança (SPIRE).
- Cada Cell é materializada como um **namespace lógico** (`cell-<tenant>-<n>`) contendo:
  - StatefulSet `huginn-core`,
  - container sidecar `yggdrasil-sidecar`,
  - ConfigMaps/Secrets isolados,
  - Services de entrada internos.

No Stamp‑MGMT, todos os componentes globais seguem o mesmo padrão (Operators + StatefulSets) em namespaces como `bifrost-control-plane`, `bifrost-security`, `bifrost-observability`.

### 3.5 Modelo de Consenso (Bifrost Chain)

A plataforma evoluiu para uma arquitetura de **Consórcio Privado (Proof-of-Authority)**, onde a integridade dos dados não depende apenas de replicação de banco de dados, mas de provas criptográficas verificáveis.

- **Authority (Svalinn):** Atua como Autoridade de Certificação e Consenso. Emite identidades de "Validator" para os Sidecars autorizados a selar blocos.
- **Ledger (Yggdrasil):** Mantém a cadeia imutável de blocos selados (`BlockHeader`) e o World State (Dados consultáveis).
- **Proposer (Huginn/Sidecar):** O Sidecar agrupa transações em micro-blocos, calcula a Merkle Root e assina o header com sua chave privada (Validator Key), criando uma prova irrefutável de autoria.

> **Benefício:** Isso garante que cada transação financeira seja parte de uma cadeia auditável e imutável. Um Stamp comprometido não consegue forjar histórico sem invalidar as assinaturas criptográficas verificadas globalmente.

---

## 4. Fluxos e Ciclos de Vida (Visão Dinâmica)

### 4.1 O Caminho do Dado (Data Routing Path)

Fluxo simplificado de uma venda:

```mermaid
sequenceDiagram
    autonumber
    participant SDK as 📱 Muninn SDK
    participant Heimdall as 🔭 Heimdall (CDN/Origin)
    participant Gateway as 🚪 Cell Gateway (Ingress)
    participant Huginn as 🐦 Huginn
    participant Sidecar as 🧭 Yggdrasil Sidecar
    participant YB as 🐘 YugabyteDB (Regional)
    participant DF as 🔴 Dragonfly (L2)

    Note over SDK, Heimdall: 1. Descoberta de Topologia
    SDK->>Heimdall: GET /maps/Merchant123.json
    Heimdall-->>SDK: Topology Map (Home + Spare Cells)
    SDK->>SDK: Valida assinatura (ES256 / Svalinn)

    Note over SDK, Gateway: 2. Roteamento Client-Side
    SDK->>Gateway: POST /authorize (mTLS, destino = Home Cell 01)

    Gateway->>Huginn: gRPC Authorize()
    Huginn->>Sidecar: GetContext(merchant_id, device_id)

    alt Cache L1 Hit
        Sidecar-->>Huginn: Contexto em RAM
    else Cache Miss
        Sidecar->>YB: SELECT ... FROM master_data_projection
        YB-->>Sidecar: Row(s)
        Sidecar->>Sidecar: Atualiza L1
        Sidecar->>DF: Atualiza L2/Projeção
        Sidecar-->>Huginn: Contexto
    end

    Huginn->>Huginn: Regras de negócio + chamada adquirente
    Huginn->>Sidecar: AppendEvent(PaymentAuthorized)
    Sidecar->>YB: INSERT INTO payment_events
    Sidecar->>DF: Atualiza status da transação/visões

    Sidecar-->>Huginn: ACK (202)
    Huginn-->>SDK: 200 OK (Approved)
```

### 4.2 Ciclo de Selagem de Bloco (Consenso PoA)

Enquanto a resposta síncrona é enviada ao cliente, o Sidecar trabalha em background para garantir a imutabilidade do dado na chain:

```mermaid
sequenceDiagram
    participant Proposer as 🥡 Sidecar (Proposer)
    participant Svalinn as 🛡️ Svalinn (Authority)
    participant Ygg as 🌳 Yggdrasil (Ledger)
    participant Verifiers as 🔦 Other Sidecars

    Note over Proposer: 1. Acumulação (Buffer)
    Proposer->>Proposer: Agrupa N transações (Micro-Batch)
    Proposer->>Proposer: Calcula Merkle Root

    Note over Proposer: 2. Assinatura (Validator ID)
    Proposer->>Proposer: Sign(BlockHeader) com Chave Privada

    Note over Proposer: 3. Publicação
    Proposer->>Ygg: PublishBlock(Header + Signature)

    Note over Ygg: 4. Validação
    Ygg->>Svalinn: Verify(ValidatorID, Signature)
    Svalinn-->>Ygg: OK (Valid & Active)

    Ygg->>Ygg: Append to Chain (Block N+1)
    Ygg-->>Verifiers: Broadcast(NewBlock)
```

### 4.3 Fluxo de Onboarding (Merchant + Device)

Fluxo completo consolida Vanir, Sindri, Brokkr, Heimdall e Svalinn:

1. **Cadastro Lógico (Backoffice → Vanir)**  
   Merchant é criado no Vanir via Portal/GraphQL.

2. **Placement (Vanir → Sindri/Brokkr)**  
   Vanir decide Home Stamp com base em regras e consulta capacidade via Sindri.

3. **Provisionamento de Cell (Brokkr)**  
   Brokkr cria uma nova Cell ou reutiliza uma existente, aplicando o _Cell Template_.

4. **Publicação de Topologia (Brokkr/Vanir → Heimdall)**  
   Eventos `CellUp` e `HomeAssigned` alimentam o Heimdall Publisher, que escreve mapas JSON no MinIO Global.

5. **Ativação de Dispositivo (Muninn ↔ Svalinn)**  
   Terminal ou app gera par de chaves no Secure Enclave, envia CSR + ActivationCode para o Svalinn, que valida o Merchant via Vanir e emite certificado X.509.

6. **Primeira Transação**  
   Muninn baixa mapa do Heimdall, estabelece mTLS com a Home Cell no Stamp e começa a transacionar.

### 4.4 Fluxo de Leitura Otimizado (Query)

Leituras de portais e relatórios são servidas via projeções otimizadas:

- consultas de backoffice usam APIs específicas (ex.: Mimir / serviços de query),
- Sidecars preferem DF (Dragonfly) como L2; se _miss_, vão ao YugabyteDB,
- leituras pesadas não impactam a via de escrita transacional (CQRS).

---

## 5. Resiliência e Continuidade

### 5.1 Survival Units (Unidades de Sobrevivência)

Cada Cell é desenhada para operar isoladamente:

- **Dependências mínimas:** Huginn + Yggdrasil Sidecar + DB regional + cache local.
- **Isolamento de falhas:** problemas em um Stamp não propagam para outros; problemas em uma Cell não derrubam o Stamp.

### 5.2 Stand-in Processing (SiP)

Quando o Sidecar detecta falha do YugabyteDB regional ou latência excessiva:

- ativa o modo **SiP**, persistindo eventos em PVC local criptografado,
- continua respondendo ao SDK conforme política (aprovar/recusar conservadoramente),
- quando o DB retorna, drena o buffer local e reenvia eventos.

### 5.3 Redução de Blast Radius

- **No nível de Stamp:** uso de múltiplos Stamps por região, com limites claros de capacidade.
- **No nível de Cell:** tenants ruidosos podem ser deslocados para novas Cells via Brokkr (Cell Splitting), sem afetar vizinhos.

### 5.4 Circuit Breakers e Fallbacks

- Circuit breakers entre Huginn e conectores ISO8583, com timeouts de negócio rígidos.
- Failover automático de Muninn da Home Cell para Spare Cells com header `x-failover-origin` para indicar a origem da migração.

### 5.5 Consistência Eventual e Garantias

- **Master Data (Vanir):** consistência forte no Stamp‑MGMT; consistência eventual (segundos) nos Stamps regionais.
- **Topologia (Yggdrasil):** controlada por Epoch; Sidecars recusam operar se drift > limiar configurado.
- **Transações:** forte consistência por partição/stamp; inter‑Stamp multi‑region apenas via processos assíncronos.

### 5.6 Disaster Recovery (DR)

- Stamp‑MGMT possui replicação intra‑AZ síncrona (Yugabyte) e replicação xCluster para um Stamp‑MGMT secundário.
- Stamps regionais podem ser recriados a partir de estado no Sindri + metadados no Yggdrasil e Vanir.
- Objetivo de RPO/RTO:
  - **Control Plane:** RPO ≈ 0, RTO < 15 min.
  - **Stamps regionais:** RPO de minutos, RTO dependente de infraestrutura (ordem de horas).

### 5.7 SLIs/SLAs de Resiliência e Roteamento

Exemplos de SLIs:

- `p99_latency_authorize < 200ms` por região.
- `availability_transaction_path >= 99.95%` por mês.
- `topology_epoch_drift < 3` entre Stamp‑MGMT e Stamps.

### 5.8 Failover entre Stamps (Hot Data Pinned)

- dados quentes permanecem "pinados" ao Home Stamp,
- quando Muninn faz failover para Spare Cell:
  - Sidecar pode ler projeções replicadas via xCluster (somente leitura),
  - parte das operações pode entrar em modo degradado (sem certas funcionalidades),
  - reconciliação total acontece quando o Home Stamp volta ou via processos batch.

### 5.9 Ciclo de Vida de Entidades (State Machine)

Entidades como Merchant e Device seguem máquinas de estado explícitas (ex.: `Pending → Active → Suspended → Closed`), com eventos de transição registrados no Journal e refletidos no Vanir.

---

## 6. Governança e Operação

### 6.0 Visão do Control Plane Global (Stamp‑MGMT)

No Stamp‑MGMT rodam todos os componentes "cérebro" da plataforma:

- **Vanir:** Master Data & Placement.
- **Yggdrasil Topology Store:** catálogo de Stamps, Shards e topologia.
- **Sindri:** orquestração de Stamps físicos.
- **Heimdall Publisher + Origin:** geração e exposição de mapas de topologia.
- **Svalinn:** PKI e ciclo de vida de certificados.
- **MinIO Global:** origem S3‑compatível para mapas Heimdall, CRLs de Svalinn, estado de Sindri, artefatos de provisionamento.
- **RabbitMQ Global:** barramento de eventos cross‑Stamp.
- **Observabilidade Global:** Thanos, Loki, Tempo/Jaeger.

### 6.1 Matriz de Autenticação (Zero Trust)

- **Dispositivos (Muninn) → Bifrost:** mTLS com certificados emitidos pelo Svalinn (Device Identity).
- **Workloads → Workloads:** mTLS via SPIFFE/SPIRE + cert‑manager (Workload Identity).
- **Usuários Humanos:** OIDC via Keycloak; tokens de acesso utilizados apenas em APIs administrativas (nunca no caminho de autorização de pagamentos).

### 6.2 Governança de Tenants

- **Identidade Lógica:** Vanir mantém a verdade sobre Merchant, Store, Terminal, Products e Activation Policies.
- **Alocação Física:** Placement Rules determinam Home Stamp; Scope pode ser expandido para múltiplos Stamps.
- **Isolamento:** cada Cell processa um subconjunto controlado de tenants, evitando vizinhos ruidosos.

### 6.3 Estratégia de Deployment Zero-Downtime

- **Huginn / Sidecars:** deployment canário + feature flags + shift gradual via Heimdall (alterando pesos de Cells).
- **Heimdall Maps:** versionamento de mapas (`version`, `ttl_seconds`) e rollbacks via Publisher.
- **Vanir / Svalinn / Yggdrasil:** upgrades coordenados no Stamp‑MGMT com janelas de manutenção planejadas, mas sem impacto transacional direto (via cache e SiP).

---

## 7. Observabilidade e Telemetria

### 7.1 Tracing Distribuído (W3C Trace Context)

- `traceparent` propagado do Muninn até Huginn, Sidecar, conectores ISO8583 e DB (quando aplicável).
- integração com Tempo/Jaeger via OTEL Exporter em todos os serviços Go.

### 7.2 Logs Estruturados

- logs em JSON com correlação por `trace_id`, `merchant_id`, `device_id`, `stamp_id`.
- níveis e campos padronizados via `bifrost-go-common`.

### 7.3 Métricas Douradas (RED Method)

- **Rate:** TPS por Cell, por Stamp, por região.
- **Errors:** taxa de erros 4xx/5xx por rota e por adquirente.
- **Duration:** histogramas de latência p50/p95/p99.

### 7.4 Metas de Nível de Serviço (SLIs/SLOs)

Exemplos de SLOs:

- 99.95% de disponibilidade mensal no endpoint `/authorize`.
- 99.9% de sucesso na publicação de mapas do Heimdall em < 5s após eventos críticos (CellUp/HomeAssigned).
- 99.99% de integridade de assinatura dos mapas (nenhum mapa inválido aceito pelo SDK).

---

## 8. Especificações de Interfaces (Contratos)

### 8.1 Contrato Público SDK → Huginn (Gateway)

- Protocolo: HTTP/2 + mTLS + Protobuf.
- Operações principais:
  - `Authorize`, `Capture`, `Cancel`, `Refund`.
- Campos core:
  - `merchant_id`, `device_id`, `idempotency_key`, `amount`, `currency`, `pan_token`, `product`, `installments`.
- Regras:
  - `idempotency_key` obrigatória (Exactly‑Once).
  - campos de Risco/Telemetry opcionais mas recomendados (geo, device, network).

### 8.2 Contrato Discovery (SDK → Heimdall)

- Protocolo: HTTPS GET (CDN ou Origin).
- Payload: JSON assinado (ES256) com:
  - `home_cell`, `spare_cells`, `ttl_seconds`, `strategy`, `integrity` (alg, kid, signature, issued_at, expires_at).
- SDK:
  - valida assinatura com chave pública embarcada,
  - aplica algoritmo de CSLB descrito em .

### 8.3 APIs de Gestão (REST/OpenAPI/GraphQL)

- **Vanir GraphQL:** operações de Master Data (`createMerchant`, `updateMerchant`, `listDevices`).
- **Sindri API (gRPC/REST):** políticas de infraestrutura, rotação de Stamps, inspeção de capacidade.
- **Heimdall API:** rebuild de mapas, operação sobre Seed Nodes.
- **Svalinn API:** emissão, rotação e revogação de certificados.

### 8.5 Estruturas da Cadeia (Protobuf)

Os contratos abaixo definem a estrutura fundamental da **Bifrost Chain**, garantindo interoperabilidade no consenso.

```protobuf
syntax = "proto3";
package bifrost.chain.v1;

// O Cabeçalho do Bloco é a única parte mantida em memória por todos os nós
message BlockHeader {
  string previous_hash = 1;   // Hash do bloco anterior (Chain Link)
  bytes merkle_root = 2;      // Raiz da árvore de transações
  int64 timestamp = 3;        // Unix Timestamp (ms)
  string proposer_id = 4;     // ID do Validador que propôs o bloco
  int64 epoch = 5;            // Janela de tempo do consenso
  int64 block_height = 6;     // Número sequencial do bloco
}

// A assinatura que prova a autoria e validade do bloco
message BlockSignature {
  string validator_id = 1;    // Identificador X.509 (SVID)
  bytes signature = 2;        // Assinatura digital (Ed25519)
  int64 signed_at = 3;        // Carimbo de tempo da assinatura
  string algorithm = 4;       // Algoritmo usado (ex: "ed25519")
}

// O Bloco completo (Header + Dados)
message Block {
  BlockHeader header = 1;
  BlockSignature signature = 2;
  repeated bytes transactions = 3; // Payloads opacos (Eventos serializados)
}
```

### 8.4 Matriz de Interfaces e SLAs

_Tabela resumida (não exaustiva):_

| Interface                | Tipo        | Latência Alvo (p95) | SLO Disponibilidade | Observações                                     |
| :----------------------- | :---------- | :------------------ | :------------------ | :---------------------------------------------- |
| Muninn → Gateway         | Sync gRPC   | < 150ms             | 99.95%              | Caminho crítico de autorização.                 |
| Gateway → Huginn         | Local gRPC  | < 5ms               | 99.99%              | Mesmo Stamp / cluster.                          |
| Huginn → Sidecar         | Local gRPC  | < 2ms               | 99.99%              | Compartilha Pod/Node.                           |
| Sidecar → Yugabyte (Hot) | YSQL        | < 15ms              | 99.95%              | Latência intra‑AZ.                              |
| Heimdall → Muninn (Maps) | HTTPS (CDN) | < 50ms (global)     | 99.99%              | Não crítico em tempo real, mas crítico p/ boot. |
| Vanir → Stamps (Eventos) | AMQP        | < 5s                | 99.9%               | Consistência eventual do catálogo.              |

---

## 9. Dependências Explícitas

### 9.1 Mapa Visual de Dependências (Bifrost)

- **Bifrost Core** depende de:
  - **Muninn** (entrada de tráfego),
  - **Heimdall** (descoberta),
  - **Svalinn** (identidade),
  - **Vanir** (Master Data),
  - **Yggdrasil** (topologia de dados),
  - **Sindri/Brokkr** (capacidade e Cells),
  - **MinIO** (artefatos, mapas, CRL),
  - **YugabyteDB + Dragonfly + RabbitMQ** (dados, cache, eventos).

---

## 10. Registros de Decisão Arquitetural (ADRs)

Lista (não exaustiva) dos ADRs referenciados:

| ID  | Título                                                                   | Escopo                   |
| :-- | :----------------------------------------------------------------------- | :----------------------- |
|     | YugabyteDB como banco distribuído padrão                                 | Dados                    |
|     | Alinhamento Event Sourcing + LSM‑Tree                                    | Dados                    |
|     | Everything on Kubernetes (Stamps + Stamp‑MGMT)                           | Infra                    |
|     | Topologia Física em Stamps                                               | Infra                    |
|     | Inteligência na Borda (CSLB + Heimdall + Muninn)                         | Edge                     |
|     | Matriz de Autenticação Zero‑Trust                                        | Segurança                |
|     | Fluxo de Leitura Otimizado (Query Side / CQRS)                           | Dados                    |
|     | Dragonfly como Cache L2                                                  | Desempenho               |
|     | Uso de LocalStack em Dev/CI para mocks de provedores                     | Observabilidade / DevOps |
|     | Arquitetura Locality-Aware com Geo-Partitioning por Home Region          | Arquitetura              |
|     | Arquitetura Celular com Survival Units (UBCs)                            | Resiliência              |
|     | Adoção de Event Sourcing e CQRS com Projeções                            | Dados                    |
|     | Modelo de Consistência Híbrido (CP para Eventos, AP para Master Data)    | Consistência             |
|     | Topologia de Dados Multi-Stamp: Hot Data Local, Master Data Replicado    | Dados                    |
|     | Abordagem Contract-First com gRPC/Protobuf para Pagamentos e Discovery   | Interfaces               |
|     | Stack de Observabilidade com OpenTelemetry e Prometheus                  | Observabilidade          |
|     | Adoção de Go como Linguagem Padrão                                       | Stack                    |
|     | YugabyteDB como Banco de Dados Global                                    | Dados                    |
|     | RabbitMQ para Mensageria Assíncrona                                      | Mensageria               |
|     | Mecanismo de Stand-in Processing (SiP)                                   | Resiliência              |
|     | Adoção de MinIO para Object Storage                                      | Storage                  |
|     | Estratégia de Provisionamento de Identidade e Segredos (Global vs Local) | Segurança                |
