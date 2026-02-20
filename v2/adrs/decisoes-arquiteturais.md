---
parent: bifrost-platform
section: adrs
---

# 14. Registros de Decisão Arquitetural (ADRs)

| ID                  | Título                                                                              | Escopo         |
| :------------------ | :---------------------------------------------------------------------------------- | :------------- |
| ADR-BIFROST-001     | PostgreSQL por Cell como banco padrão (CloudNativePG Operator)                        | Dados          |
| ADR-BIFROST-002     | Log transacional append-only com PostgreSQL (auditoria PCI-DSS)                       | Dados          |
| ADR-BIFROST-003     | Everything on Kubernetes (Stamps + Stamp-MGMT)                                       | Infra          |
| ADR-BIFROST-004     | Topologia Física em Stamps                                                           | Infra          |
| ADR-BIFROST-005     | Inteligência na Borda (CSLB + [Heimdall](../services/heimdall.md) + [Muninn](../services/muninn.md))                                    | Edge           |
| ADR-BIFROST-006     | Matriz de Autenticação Zero-Trust                                                    | Segurança      |
| ADR-BIFROST-007     | Cache em duas camadas: Caffeine L1 in-process (latência zero, resiliência) + Dragonfly L2 por Stamp (pool compartilhado) | Dados          |
| ADR-BIFROST-008     | Dragonfly como Cache L2 por Stamp (1 instância compartilhada entre Cells, somente cache LRU)                            | Desempenho     |
| ADR-BIFROST-009     | Uso de LocalStack em Dev/CI para mocks de provedores                                 | DevOps         |
| ADR-BIFROST-010     | Arquitetura Locality-Aware com Geo-Partitioning por Home Region                      | Arquitetura    |
| ADR-BIFROST-011     | Arquitetura Celular com Survival Units                                               | Resiliência    |
| ADR-BIFROST-012     | Modelo append-only para log transacional (sem UPDATE/DELETE)                          | Dados          |
| ADR-BIFROST-013     | Modelo de Consistência Híbrido (CP para Eventos, AP para Master Data)                | Consistência   |
| ADR-BIFROST-014     | Topologia de Dados Multi-Stamp: Hot Data Local, Master Data Replicado                | Dados          |
| ADR-BIFROST-016     | Stack de Observabilidade com OpenTelemetry e Prometheus                               | Observabilidade |
| ADR-BIFROST-017-v2  | Java 21/Quarkus como runtime padrão (Go apenas para Operators K8s)                   | Stack          |
| ADR-BIFROST-018-v2  | Kafka Global (KRaft) como backbone de mensageria assíncrona. Substitui RabbitMQ       | Mensageria     |
| ADR-BIFROST-019     | Mecanismo de Stand-in Processing (SiP) com buffer no [Huginn](../services/huginn.md)                          | Resiliência    |
| ADR-BIFROST-021     | Estratégia de Provisionamento de Identidade e Segredos (Global vs Local)             | Segurança      |
| ADR-BIFROST-022     | REST/JSON com OpenAPI 3.0 para todos os contratos                                    | Interfaces     |
| ADR-BIFROST-024     | Remoção do Yggdrasil: redistribuição para [Huginn](../services/huginn.md), [Vanir](../services/vanir.md) e PostgreSQL                  | Arquitetura    |
| ADR-BIFROST-025     | Remoção do MinIO: APIs REST, PostgreSQL e cloud-native object storage                 | Storage        |
| ADR-BIFROST-026     | Absorção de Mimir como módulo interno do [Huginn](../services/huginn.md) (huginn-protocol-module)              | Arquitetura    |
| ADR-BIFROST-027-v2  | [Vanir](../services/vanir.md): migração de GraphQL para REST. Publicação de eventos via Kafka Global          | Interfaces     |
| ADR-BIFROST-028-v2  | PostgreSQL por Cell substituindo YugabyteDB. Centralização via Kafka Global + kafka_fallback | Dados          |
| ADR-BIFROST-029     | Kafka Global substitui RabbitMQ. Kafka Fallback pattern (buffer local em PG) para resiliência | Mensageria     |
