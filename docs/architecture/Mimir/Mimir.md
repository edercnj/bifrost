---
id: mimir-operational-intelligence
title: Mimir
type: Solution-Architecture
version: 1.0.0
tech_stack:
  ["Elasticsearch 8.13", "Kibana", "Go 1.21", "React / Next.js", "Keycloak"]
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
| **Well of Knowledge** | O Data Lake operacional (Elasticsearch + YugabyteDB) onde os dados são projetados para consumo humano.                |
| **Projeção**          | Cópia desnormalizada e enriquecida de um evento transacional, otimizada para leitura (Read Model).                    |
| **Merchant Portal**   | Console web onde o lojista visualiza suas vendas, extratos e gráficos.                                                |
| **Backoffice**        | Console administrativa para o time de Suporte e Operações do Bifrost.                                                 |
| **BFF**               | _Backend-for-Frontend_. Camada de API que agrega dados de múltiplos microsserviços para servir o Frontend.            |

---

## 1. Sumário Executivo

O **Mimir** não é apenas um portal ou um frontend. Ele é o **Ecossistema de Inteligência Operacional** do Bifrost, responsável por todo o ciclo de vida do dado após a transação (Post-Transaction Lifecycle).

Enquanto o Huginn foca em processar a transação atual em <200ms (Write-Side), o Mimir foca em ingerir, processar, armazenar e servir o histórico de milhões de transações com flexibilidade (Read-Side).

> **Nota Mitológica:** Mimir é o guardião do "Poço da Sabedoria" sob a raiz de Yggdrasil. Odin sacrificou um olho para beber deste poço e ganhar onisciência. Analogamente, o Mimir "bebe" do fluxo de eventos do Yggdrasil para prover visão total sobre a operação.

---

## 2. Pilares de Responsabilidade (Core Responsibilities)

O Mimir sustenta quatro pilares fundamentais que transformam dados brutos em inteligência acionável:

### 2.1 Projeção e Enriquecimento (The Translator)

O Huginn emite eventos técnicos ("bancariês") otimizados para máquina (ISO8583, códigos binários).

- **Responsabilidade:** O Mimir intercepta esses eventos e os traduz para uma linguagem de domínio rica e legível ("humanês").
- **Ação:** Desnormalização de dados. Ex: Converter um `merchant_id` e `terminal_code` em um documento JSON contendo "Nome da Loja", "Endereço", "Modelo do POS" e "Status da Transação".

### 2.2 Indexação e Organização (The Librarian)

O YugabyteDB armazena dados de forma transacional e normalizada, o que é ineficiente para buscas complexas.

- **Responsabilidade:** Organizar a informação em estruturas de dados otimizadas para recuperação (Inverted Indices).
- **Ação:** Gerenciamento de índices no Elasticsearch, garantindo que qualquer transação possa ser encontrada por metadados arbitrários (ex: versão do firmware, bin do cartão) em milissegundos.

### 2.3 Inteligência e Agregação (The Analyst)

O banco transacional não deve ser onerado com queries analíticas pesadas (`GROUP BY`, `SUM`).

- **Responsabilidade:** Calcular métricas de negócio em tempo real (Real-time Analytics).
- **Ação:** Executar agregações no Elasticsearch para responder perguntas como "Qual o volume total de vendas da loja X nas últimas 6 horas?" sem impactar a performance de autorização do Huginn.

### 2.4 Camada de Serventia (The Oracle)

A inteligência precisa ser entregue de forma segura e consumível para diferentes atores.

- **Responsabilidade:** Expor os dados processados através de APIs seguras e otimizadas (BFF - Backend for Frontend).
- **Ação:** Servir tanto o **Merchant Portal** (Lojista) quanto o **Backoffice** (Suporte), aplicando regras de mascaramento de dados (PCI-DSS) e controle de acesso (RBAC) antes que o dado chegue à tela.

---

## 3. Stack Tecnológico

| Componente        | Tecnologia                   | Papel               | Justificativa                                                                           |
| :---------------- | :--------------------------- | :------------------ | :-------------------------------------------------------------------------------------- |
| **Search Engine** | **Elasticsearch 8.13**       | **Core Search**     | Busca textual ("fuzzy"), filtros complexos e agregações (Dashboards) em tempo real.     |
| **Detail Store**  | **YugabyteDB (via Sidecar)** | **Source of Truth** | O Mimir não duplica o dado bruto. Para ver detalhes, ele consulta o YugabyteDB pelo ID. |
| **API Layer**     | **Go 1.21 / GraphQL**        | **BFF**             | Agrega dados do Elastic (IDs) e Yugabyte (Detalhes) para entregar JSON pronto.          |
| **Frontend**      | **React / Next.js**          | **Portals**         | Interfaces ricas e responsivas para Lojistas e Admins.                                  |
| **Ingestion**     | **Benthos / Vector**         | **ETL**             | Pipelines que consomem eventos do NATS/Kafka e indexam no Elastic.                      |

---

## 4. Princípios e Arquitetura

### 4.1 O Fluxo da Sabedoria (Data Flow)

O Mimir não cria dados; ele projeta dados criados pelo Huginn.

```mermaid
flowchart LR
    subgraph Transactional_World ["⚡ Transactional World (Write)"]
        Huginn[🐦 Huginn] -- "Event: Authorized" --> Bus[🚌 Event Bus `NATS`]
    end

    subgraph Mimir_World ["👁️ Mimir World (Read)"]
        Bus -- "Consume" --> Ingestor[📥 Mimir Ingestor]

        Ingestor -- "Index (Search)" --> Elastic[("🔎 Elasticsearch")]

        User((👤 User)) -- "Search 'Padaria'" --> Portal[💻 Merchant Portal]
        Portal -- "Query" --> BFF[🔌 Mimir BFF]

        BFF -- "1. Search IDs" --> Elastic
        BFF -- "2. Get Details (via Sidecar)" --> Yuga[(YugabyteDB)]
    end
```

### 4.2 Por que Elasticsearch?

O uso do Elasticsearch é justificado pelos seguintes casos de uso que são inviáveis em bancos SQL/NoSQL comuns:

1.  **Busca Textual (Full-Text Search):** Encontrar "Starbucks" mesmo se o usuário digitar "Starbuks" (Fuzzy Matching).
2.  **Agregações em Tempo Real:** Calcular "Total de Vendas por BIN do Cartão nas últimas 6 horas" em milissegundos.
3.  **Filtros Arbitrários:** Permitir que o Backoffice filtre por qualquer campo do JSON (ex: `metadata.terminal_info.firmware_version`) sem precisar criar índices prévios no banco.

---

## 5. Componentes e Serviços

### 5.1 Mimir Ingestor (The Drinker)

Worker em Go que consome eventos de domínio (`payment.authorized`, `merchant.created`) e os transforma em documentos de leitura.

- **Responsabilidade:** Desnormalização. Junta dados de Merchant + Transação em um único JSON plano para facilitar busca.

### 5.2 Mimir BFF (The Oracle)

API que serve os Portais.

- **Pattern:** API Gateway / BFF.
- **Features:** Mascaramento de dados sensíveis (PCI-DSS), Paginação, Exportação (CSV/PDF).

### 5.3 Portais (Frontends)

Os portais são apenas as interfaces visuais que consomem a inteligência do Mimir.

- **Merchant Portal:** Visão do cliente (Extrato, Vendas, Chargebacks).
- **Admin Console:** Visão do operador (Monitoramento, Fraude, Suporte N2/N3).

---

## 6. Resiliência e Latência

- **Consistência Eventual:** O Mimir aceita um _lag_ de indexação de ~1 a 2 segundos. O usuário pode autorizar uma venda e ela demorar 1s para aparecer no extrato.
- **Replayability:** Se o índice do Elastic corromper, podemos reconstruí-lo reprocessando os eventos do Yggdrasil (Source of Truth).

---

## 7. Dependências

| Dependência       | Criticidade | Impacto da Falha                                                                                       |
| :---------------- | :---------- | :----------------------------------------------------------------------------------------------------- |
| **Event Bus**     | **Crítica** | Se o barramento parar, o Mimir para de receber atualizações (Stale Data).                              |
| **Elasticsearch** | **Alta**    | Busca e Dashboards ficam indisponíveis. Detalhes ainda podem ser vistos se souber o ID (via Yugabyte). |
| **Keycloak**      | **Alta**    | Ninguém loga nos portais.                                                                              |

---
