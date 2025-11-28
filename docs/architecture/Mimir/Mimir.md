---
id: mimir-operational-intelligence
title: Mimir
type: Solution-Architecture
version: 1.0.0
tech_stack:
  [
    "Elasticsearch 8.13",
    "Kibana",
    "MongoDB 7.0",
    "Go 1.21",
    "React / Next.js",
    "Keycloak",
  ]
domain: Operational-Intelligence
owners: ["Data Platform Team"]
status: Draft
---

# 👁️ Mimir

**Tipo:** Especificação de Sistema (Operational Intelligence)
**Versão:** 1.0.0
**Status:** Draft
**Escopo:** Global (Read-Side & Backoffice)

---

## 0. Glossário Ubíquo (Domain Dictionary)

| Termo                 | Definição                                                                                                             |
| :-------------------- | :-------------------------------------------------------------------------------------------------------------------- |
| **Mimir**             | O "Sábio". Sistema responsável pela Inteligência Operacional, Busca e Visualização de dados. É o "Google" do Bifrost. |
| **Well of Knowledge** | O Data Lake operacional (Elasticsearch + MongoDB) onde os dados são projetados para consumo humano.                   |
| **Projeção**          | Cópia desnormalizada e enriquecida de um evento transacional, otimizada para leitura (Read Model).                    |
| **Merchant Portal**   | Console web onde o lojista visualiza suas vendas, extratos e gráficos.                                                |
| **Backoffice**        | Console administrativa para o time de Suporte e Operações do Bifrost.                                                 |
| **BFF**               | _Backend-for-Frontend_. Camada de API que agrega dados de múltiplos microsserviços para servir o Frontend.            |

---

## 1. Sumário Executivo

O **Mimir** é o sistema que responde às perguntas que o YugabyteDB (transacional) não consegue responder eficientemente. Enquanto o Huginn foca em processar a transação atual em <200ms, o Mimir foca em analisar o histórico de milhões de transações com flexibilidade.

> **Nota Mitológica:** Mimir é o guardião do "Poço da Sabedoria" sob a raiz de Yggdrasil. Odin sacrificou um olho para beber deste poço e ganhar onisciência. Analogamente, o Mimir "bebe" do fluxo de eventos do Yggdrasil para prover visão total sobre a operação.

Ele resolve o problema de **"Read-Side Complexity"** no padrão CQRS. Sem o Mimir, teríamos que fazer _Full Table Scans_ no banco transacional para gerar relatórios, o que derrubaria a performance de autorização.

---

## 2. Stack Tecnológico

| Componente        | Tecnologia             | Papel            | Justificativa                                                                           |
| :---------------- | :--------------------- | :--------------- | :-------------------------------------------------------------------------------------- |
| **Search Engine** | **Elasticsearch 8.13** | **Core Search**  | Busca textual ("fuzzy"), filtros complexos e agregações (Dashboards) em tempo real.     |
| **Read Store**    | **MongoDB 7.0**        | **Detail Store** | Armazena o documento JSON completo da transação (recibo) para visualização de detalhes. |
| **API Layer**     | **Go 1.21 / GraphQL**  | **BFF**          | Agrega dados do Elastic e Mongo para entregar JSON pronto para o Frontend.              |
| **Frontend**      | **React / Next.js**    | **Portals**      | Interfaces ricas e responsivas para Lojistas e Admins.                                  |
| **Ingestion**     | **Benthos / Vector**   | **ETL**          | Pipelines que consomem eventos do NATS/Kafka e indexam no Elastic.                      |

---

## 3. Princípios e Arquitetura

### 3.1 O Fluxo da Sabedoria (Data Flow)

O Mimir não cria dados; ele projeta dados criados pelo Huginn.

```mermaid
flowchart LR
    subgraph Transactional_World ["⚡ Transactional World (Write)"]
        Huginn[🐦 Huginn] -- "Event: Authorized" --> Bus[🚌 Event Bus "NATS"]
    end

    subgraph Mimir_World ["👁️ Mimir World (Read)"]
        Bus -- "Consume" --> Ingestor[📥 Mimir Ingestor]

        Ingestor -- "Index (Search)" --> Elastic[("🔎 Elasticsearch")]
        Ingestor -- "Store (Detail)" --> Mongo[("🍃 MongoDB")]

        User((👤 User)) -- "Search 'Padaria'" --> Portal[💻 Merchant Portal]
        Portal -- "Query" --> BFF[🔌 Mimir BFF]

        BFF -- "1. Search IDs" --> Elastic
        BFF -- "2. Get Details" --> Mongo
    end
```

### 3.2 Por que Elasticsearch?

O uso do Elasticsearch é justificado pelos seguintes casos de uso que são inviáveis em bancos SQL/NoSQL comuns:

1.  **Busca Textual (Full-Text Search):** Encontrar "Starbucks" mesmo se o usuário digitar "Starbuks" (Fuzzy Matching).
2.  **Agregações em Tempo Real:** Calcular "Total de Vendas por BIN do Cartão nas últimas 6 horas" em milissegundos.
3.  **Filtros Arbitrários:** Permitir que o Backoffice filtre por qualquer campo do JSON (ex: `metadata.terminal_info.firmware_version`) sem precisar criar índices prévios no banco.

---

## 4. Componentes e Serviços

### 4.1 Mimir Ingestor (The Drinker)

Worker em Go que consome eventos de domínio (`payment.authorized`, `merchant.created`) e os transforma em documentos de leitura.

- **Responsabilidade:** Desnormalização. Junta dados de Merchant + Transação em um único JSON plano para facilitar busca.

### 4.2 Mimir BFF (The Oracle)

API que serve os Portais.

- **Pattern:** API Gateway / BFF.
- **Features:** Mascaramento de dados sensíveis (PCI-DSS), Paginação, Exportação (CSV/PDF).

### 4.3 Portais

- **Merchant Portal:** Visão do cliente (Extrato, Vendas, Chargebacks).
- **Admin Console:** Visão do operador (Monitoramento, Fraude, Suporte N2/N3).

---

## 5. Resiliência e Latência

- **Consistência Eventual:** O Mimir aceita um _lag_ de indexação de ~1 a 2 segundos. O usuário pode autorizar uma venda e ela demorar 1s para aparecer no extrato.
- **Replayability:** Se o índice do Elastic corromper, podemos reconstruí-lo reprocessando os eventos do Yggdrasil (Source of Truth).

---

## 6. Dependências

| Dependência       | Criticidade | Impacto da Falha                                                                                   |
| :---------------- | :---------- | :------------------------------------------------------------------------------------------------- |
| **Event Bus**     | **Crítica** | Se o barramento parar, o Mimir para de receber atualizações (Stale Data).                          |
| **Elasticsearch** | **Alta**    | Busca e Dashboards ficam indisponíveis. Detalhes ainda podem ser vistos no Mongo (se souber o ID). |
| **Keycloak**      | **Alta**    | Ninguém loga nos portais.                                                                          |

---
