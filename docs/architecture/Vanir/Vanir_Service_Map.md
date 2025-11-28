# Vanir — Mapa de Serviços, Operadores e Componentes

## 1. Visão Geral

O **Vanir** é o hub centralizado de Master Data e Placement. Sua arquitetura é centrada em um serviço singleton de escrita (`vanir-core`) apoiado por um banco de dados distribuído (`vanir-db-global`) e conectores de ingestão (`vanir-cdc-connector`).

## 2. Serviços e Sidecars a serem criados

| Nome técnico sugerido | Tipo         | Descrição                                                                                                          | Origem no documento         | Implícito/Explícito | Observações                      |
| --------------------- | ------------ | ------------------------------------------------------------------------------------------------------------------ | --------------------------- | ------------------- | -------------------------------- |
| `vanir-core`          | Service      | Núcleo do Control Plane. Expõe APIs gRPC (interno) e GraphQL (backoffice). Gerencia Placement Rules e Master Data. | Seção 2 (Stack Tecnológico) | Explícito           | Singleton global. Escrito em Go. |
| `vanir-cdc-connector` | Worker / Job | Processo de ingestão de dados legados via CDC.                                                                     | Seção 2 (Integration)       | Implícito           | Responsável por "Legacy Sync".   |

## 3. Operadores, CRDs e Infra Declarativa

_(Não aplicável. Vanir opera como serviço tradicional no Control Plane, sem padrão de Operador Kubernetes descrito.)_

## 4. Databases, Schemas e Storage

| Nome técnico sugerido | Tipo              | Descrição                                                                          | Origem no documento | Implícito/Explícito | Observações                     |
| --------------------- | ----------------- | ---------------------------------------------------------------------------------- | ------------------- | ------------------- | ------------------------------- |
| `vanir-db-global`     | YugabyteDB (YSQL) | Banco de dados global distribuído. Armazena Merchants, Stores, Terminais e Regras. | Seção 2 (Storage)   | Explícito           | Configurado com `SERIALIZABLE`. |

## 5. Tópicos, Filas e Event Streams

| Nome técnico sugerido  | Tipo                      | Descrição                                                                        | Origem no documento | Implícito/Explícito | Observações                |
| ---------------------- | ------------------------- | -------------------------------------------------------------------------------- | ------------------- | ------------------- | -------------------------- |
| `bifrost.vanir.events` | RabbitMQ Exchange (Topic) | Exchange principal para publicação de Catalog Events (`merchant.created`, etc.). | Seção 2 (Events)    | Explícito           | `publisher_confirms=true`. |

## 6. SDKs e Bibliotecas Internas

_(Não aplicável. Consumidores usam gRPC stubs gerados ou Muninn SDK.)_

## 7. Diagramas Necessários

- [ ] **Diagrama de Implantação (Deployment):** Detalhando a relação entre `vanir-core`, `vanir-cdc-connector` e `vanir-db-global`.
- [ ] **Diagrama de Sequência (CDC Ingestion):** Detalhando o fluxo de sincronização do Legacy ERP para o Vanir.

## 8. Alterações necessárias no arquivo de arquitetura

- [ ] **Seção 2 (Stack Tecnológico):** Formalizar `vanir-cdc-connector` como componente distinto.
- [ ] **Seção 9 (Dependências):** Adicionar dependência explícita do `vanir-cdc-connector` para o `Legacy ERP`.
