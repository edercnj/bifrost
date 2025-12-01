# Catálogo Global de ADRs (Architecture Decision Records)

Este documento centraliza a listagem de todas as decisões arquiteturais registradas na plataforma Bifrost, organizadas por componente.

## 🌈 Bifrost (Platform Core)

Decisões transversais que afetam toda a plataforma.

| ID                                        | Título                                                                          |
| :---------------------------------------- | :------------------------------------------------------------------------------ |
| [ADR-BIFROST-01](./ADR/ADR-BIFROST-01.md) | Arquitetura Locality-Aware com Geo-Partitioning por Home Region                 |
| [ADR-BIFROST-02](./ADR/ADR-BIFROST-02.md) | Arquitetura Celular com Survival Units (UBCs)                                   |
| [ADR-BIFROST-03](./ADR/ADR-BIFROST-03.md) | Adoção de Event Sourcing e CQRS com Projeções                                   |
| [ADR-BIFROST-04](./ADR/ADR-BIFROST-04.md) | Escolha do YugabyteDB como Banco Distribuído Único                              |
| [ADR-BIFROST-05](./ADR/ADR-BIFROST-05.md) | Modelo de Consistência Híbrido (CP para Eventos, AP para Master Data)           |
| [ADR-BIFROST-06](./ADR/ADR-BIFROST-06.md) | Modelagem do Payment Journal Otimizada para LSM (Append-Only)                   |
| [ADR-BIFROST-07](./ADR/ADR-BIFROST-07.md) | Estratégia "Everything on Kubernetes" com StatefulSets para Workloads Statefull |
| [ADR-BIFROST-08](./ADR/ADR-BIFROST-08.md) | Multi-Cloud com Infrastructure Stamps e Auto-Scaling em Dois Níveis             |
| [ADR-BIFROST-09](./ADR/ADR-BIFROST-09.md) | Edge-First com Client-Side Load Balancing (Muninn + Heimdall)                   |
| [ADR-BIFROST-10](./ADR/ADR-BIFROST-10.md) | Separação de Segurança: Svalinn (mTLS/PKI) vs Keycloak (Humanos)                |
| [ADR-BIFROST-11](./ADR/ADR-BIFROST-11.md) | Estratégia de Cache em Camadas (L1 em Sidecar, L2 Redis)                        |
| [ADR-BIFROST-12](./ADR/ADR-BIFROST-12.md) | Topologia de Dados Multi-Stamp: Hot Data Local, Master Data Replicado           |
| [ADR-BIFROST-13](./ADR/ADR-BIFROST-13.md) | Abordagem Contract-First com gRPC/Protobuf para Pagamentos e Discovery          |
| [ADR-BIFROST-14](./ADR/ADR-BIFROST-14.md) | Stack de Observabilidade com OpenTelemetry e Prometheus                         |
| [ADR-BIFROST-17](./ADR/ADR-BIFROST-17.md) | Adoção de Go como Linguagem Padrão                                              |
| [ADR-BIFROST-18](./ADR/ADR-BIFROST-18.md) | YugabyteDB como Banco de Dados Global                                           |
| [ADR-BIFROST-19](./ADR/ADR-BIFROST-19.md) | RabbitMQ para Mensageria Assíncrona                                             |
| [ADR-BIFROST-20](./ADR/ADR-BIFROST-20.md) | Mecanismo de Stand-in Processing (SiP)                                          |
| [ADR-BIFROST-21](./ADR/ADR-BIFROST-21.md) | Migração de Redis para Dragonfly (Cache L2)                                     |
| [ADR-BIFROST-22](./ADR/ADR-BIFROST-22.md) | Adoção de MinIO para Object Storage                                             |
| [ADR-BIFROST-23](./ADR/ADR-BIFROST-23.md) | Uso de LocalStack para Ambiente Local/CI AWS-Like                               |
| [ADR-BIFROST-24](./ADR/ADR-BIFROST-24.md) | Estratégia de Provisionamento de Identidade e Segredos (Global vs Local)        |

## 🔨 Brokkr (Local Operator)

Gerenciamento de ciclo de vida de Células (UBCs) dentro de um Stamp.

| ID                                                 | Título                                                                                |
| :------------------------------------------------- | :------------------------------------------------------------------------------------ |
| [ADR-BROKKR-01](../../Brokkr/ADR/ADR-BROKKR-01.md) | Escopo Local por Infrastructure Stamp e Subordinação ao Sindri Global                 |
| [ADR-BROKKR-02](../../Brokkr/ADR/ADR-BROKKR-02.md) | Implementação do Brokkr como Kubernetes Operator (Reconciliation Loop + CRDs)         |
| [ADR-BROKKR-03](../../Brokkr/ADR/ADR-BROKKR-03.md) | Proibição de Auto-Provisionamento pela UBC e Centralização da Mitose no Brokkr        |
| [ADR-BROKKR-04](../../Brokkr/ADR/ADR-BROKKR-04.md) | Estratégia de Mitose Baseada em Métricas Prometheus e Thresholds Declarativos         |
| [ADR-BROKKR-05](../../Brokkr/ADR/ADR-BROKKR-05.md) | Processo Atômico de Provisionamento de UBC (Namespace, DB, StatefulSets e Publicação) |
| [ADR-BROKKR-06](../../Brokkr/ADR/ADR-BROKKR-06.md) | Estratégia Padrão de Dados "Fresh Start" para Novas Células (UBCs)                    |
| [ADR-BROKKR-07](../../Brokkr/ADR/ADR-BROKKR-07.md) | Estratégia Avançada de Cell Splitting por Tenant sem Migração Física de Dados         |
| [ADR-BROKKR-08](../../Brokkr/ADR/ADR-BROKKR-08.md) | Safety Rails de Auto-Scaling (Stamp Cap, Cool-Down e Anti-Flapping)                   |
| [ADR-BROKKR-09](../../Brokkr/ADR/ADR-BROKKR-09.md) | Uso de CRDs CellAutoscaler e UnifiedBusinessCell como Contrato Declarativo do Brokkr  |
| [ADR-BROKKR-10](../../Brokkr/ADR/ADR-BROKKR-10.md) | Estratégia Fail-Static em Caso de Cegueira de Métricas                                |

## 👁️ Heimdall (Discovery)

Serviço de descoberta de topologia e roteamento inteligente.

| ID                                                       | Título                                                                         |
| :------------------------------------------------------- | :----------------------------------------------------------------------------- |
| [ADR-HEIMDALL-01](../../Heimdall/ADR/ADR-HEIMDALL-01.md) | Heimdall como Serviço de Discovery para Muninn com Client-Side Load Balancing  |
| [ADR-HEIMDALL-02](../../Heimdall/ADR/ADR-HEIMDALL-02.md) | Arquitetura Híbrida CDN Static First com Fallback P2P em UBCs                  |
| [ADR-HEIMDALL-03](../../Heimdall/ADR/ADR-HEIMDALL-03.md) | Publicação Automatizada de Topologia via Heimdall Publisher Reagindo ao Brokkr |
| [ADR-HEIMDALL-04](../../Heimdall/ADR/ADR-HEIMDALL-04.md) | Representar Topologia como Documento JSON Assinado Consumido via HTTP GET      |
| [ADR-HEIMDALL-05](../../Heimdall/ADR/ADR-HEIMDALL-05.md) | Validação Criptográfica Obrigatória do Cell Map no SDK (Integrity First)       |
| [ADR-HEIMDALL-06](../../Heimdall/ADR/ADR-HEIMDALL-06.md) | Máquina de Estados de Cache no SDK (COLD/WARM/IDLE/PANIC) e Uso de ETag        |
| [ADR-HEIMDALL-07](../../Heimdall/ADR/ADR-HEIMDALL-07.md) | Uso de Seed Nodes com DNS Rotativo para Bootstrapping e Mitigação de Ataques   |
| [ADR-HEIMDALL-08](../../Heimdall/ADR/ADR-HEIMDALL-08.md) | Uso de Jitter e Exponential Backoff no Fallback para Evitar Thundering Herd    |
| [ADR-HEIMDALL-09](../../Heimdall/ADR/ADR-HEIMDALL-09.md) | Estratégia de Chaves Regionais e Keyring no SDK para Conter Blast Radius       |
| [ADR-HEIMDALL-10](../../Heimdall/ADR/ADR-HEIMDALL-10.md) | Rotação de Chaves e Comandos de Emergência sem Atualização de SDK              |
| [ADR-HEIMDALL-11](../../Heimdall/ADR/ADR-HEIMDALL-11.md) | Estratégia de Roteamento Sticky (Home Cell)                                    |

## 🐦 Huginn (Orchestrator)

Orquestrador de transações e regras de negócio.

| ID                                                 | Título                                                                                      |
| :------------------------------------------------- | :------------------------------------------------------------------------------------------ |
| [ADR-HUGINN-01](../../Huginn/ADR/ADR-HUGINN-01.md) | Huginn como Orquestrador Stateless com Data Plane em Sidecar Local                          |
| [ADR-HUGINN-02](../../Huginn/ADR/ADR-HUGINN-02.md) | Uso de Go 1.21, gRPC Interno e ISO8583/TCP Externo                                          |
| [ADR-HUGINN-03](../../Huginn/ADR/ADR-HUGINN-03.md) | Aggregated Context Fetch (GetPaymentContext) ao Invés de N+1 Consultas                      |
| [ADR-HUGINN-04](../../Huginn/ADR/ADR-HUGINN-04.md) | Adoção de Event Sourcing no Huginn com APPEND de Fatos e Projeções no Sidecar               |
| [ADR-HUGINN-05](../../Huginn/ADR/ADR-HUGINN-05.md) | Fluxo de Autorização Zero-Latency com Resposta após Aceite do Sidecar (Write-Behind)        |
| [ADR-HUGINN-06](../../Huginn/ADR/ADR-HUGINN-06.md) | Tratamento de Ghost Transactions via Late Reversal nos Conectores                           |
| [ADR-HUGINN-07](../../Huginn/ADR/ADR-HUGINN-07.md) | Estratégia de Blind Reversal para Failover entre Células (UBCs)                             |
| [ADR-HUGINN-08](../../Huginn/ADR/ADR-HUGINN-08.md) | Stand-in Processing (SiP) Gerenciado pelo Sidecar com Buffer em Disco e Draining Controlado |
| [ADR-HUGINN-09](../../Huginn/ADR/ADR-HUGINN-09.md) | Isolamento de Conectores ISO8583 em Pods Dedicados (Bulkhead Pattern)                       |
| [ADR-HUGINN-10](../../Huginn/ADR/ADR-HUGINN-10.md) | Estratégia de Idempotência com Chaves de Requisição                                         |

## 📦 Muninn (Smart SDK)

SDK inteligente embarcado nos dispositivos clientes.

| ID                                                 | Título                                                                               |
| :------------------------------------------------- | :----------------------------------------------------------------------------------- |
| [ADR-MUNINN-01](../../Muninn/ADR/ADR-MUNINN-01.md) | Muninn como Smart SDK Único e Porta Oficial de Entrada da Plataforma                 |
| [ADR-MUNINN-02](../../Muninn/ADR/ADR-MUNINN-02.md) | Princípio Thin Client – Coleta Apenas de Dados de Jornada e Não de Regras ou Chaves  |
| [ADR-MUNINN-03](../../Muninn/ADR/ADR-MUNINN-03.md) | Uso de Heimdall e CSLB para Descoberta e Roteamento entre Células (UBCs)             |
| [ADR-MUNINN-04](../../Muninn/ADR/ADR-MUNINN-04.md) | Validação Criptográfica Obrigatória do Mapa de Topologia e Suporte a key_id          |
| [ADR-MUNINN-05](../../Muninn/ADR/ADR-MUNINN-05.md) | Estratégia de Cache e Atualização de Topologia (Boot Bloqueante, TTL e Lazy Refresh) |
| [ADR-MUNINN-06](../../Muninn/ADR/ADR-MUNINN-06.md) | Uso de Seed Nodes com DNS Rotativo em Vez de IPs Fixos para Bootstrapping            |
| [ADR-MUNINN-07](../../Muninn/ADR/ADR-MUNINN-07.md) | Proteção Anti-Thundering Herd em Fallback (Jitter e Exponential Backoff)             |
| [ADR-MUNINN-08](../../Muninn/ADR/ADR-MUNINN-08.md) | Uso de Idempotency-Key Gerada no Dispositivo para Garantir Exactly-Once Delivery     |
| [ADR-MUNINN-09](../../Muninn/ADR/ADR-MUNINN-09.md) | Tratamento do panToken como Envelope E2EE Opaco e Não Interpretável pelo SDK         |
| [ADR-MUNINN-10](../../Muninn/ADR/ADR-MUNINN-10.md) | Estratégia Zero Trust com mTLS Obrigatório na Borda                                  |
| [ADR-MUNINN-11](../../Muninn/ADR/ADR-MUNINN-11.md) | Estratégia Offline First Parcial (Store & Forward)                                   |
| [ADR-MUNINN-12](../../Muninn/ADR/ADR-MUNINN-12.md) | Rotação Automática de Identidade (Self-Rotation)                                     |

## 🏛️ Vanir (Master Data)

Gerenciamento de dados mestres e configuração global.

| ID                                              | Título                                                                   |
| :---------------------------------------------- | :----------------------------------------------------------------------- |
| [ADR-VANIR-20](../../Vanir/ADR/ADR-VANIR-20.md) | Vanir como Centralized Master Data Hub e Fonte Única de Verdade          |
| [ADR-VANIR-21](../../Vanir/ADR/ADR-VANIR-21.md) | Desacoplamento de Placement (Home Stamp Dinâmico)                        |
| [ADR-VANIR-22](../../Vanir/ADR/ADR-VANIR-22.md) | Replicação de Master Data Orientada a Eventos (Event-Driven Replication) |

## 🔥 Sindri (Global Provisioner)

Provisionador de infraestrutura global e stamps.

| ID                                                 | Título                                                                                |
| :------------------------------------------------- | :------------------------------------------------------------------------------------ |
| [ADR-SINDRI-01](../../Sindri/ADR/ADR-SINDRI-01.md) | Sindri como Global Infrastructure Provisioner e Orquestrador de Stamps                |
| [ADR-SINDRI-02](../../Sindri/ADR/ADR-SINDRI-02.md) | Modelo Infrastructure Stamp como Unidade Atômica de Capacidade Regional               |
| [ADR-SINDRI-03](../../Sindri/ADR/ADR-SINDRI-03.md) | Stack do Sindri com Crossplane/Terraform, Cluster API e Prometheus Federation         |
| [ADR-SINDRI-04](../../Sindri/ADR/ADR-SINDRI-04.md) | Loop de Auto-Scaling Global baseado em Regional Capacity e Thresholds                 |
| [ADR-SINDRI-05](../../Sindri/ADR/ADR-SINDRI-05.md) | Pipeline de Provisionamento de Stamp em Fases (Infra, Dados, Bootstrap)               |
| [ADR-SINDRI-06](../../Sindri/ADR/ADR-SINDRI-06.md) | Stamp Rotation e Blue/Green para Atualização de Clusters Kubernetes                   |
| [ADR-SINDRI-07](../../Sindri/ADR/ADR-SINDRI-07.md) | Governança de Custos com Budget Cap e T-Shirt Sizing de Stamps                        |
| [ADR-SINDRI-08](../../Sindri/ADR/ADR-SINDRI-08.md) | Alta Disponibilidade Global do Sindri com Leader Election via YugabyteDB              |
| [ADR-SINDRI-09](../../Sindri/ADR/ADR-SINDRI-09.md) | Uso de CRDs InfrastructurePolicy e StampStatus como Contrato Declarativo com o Sindri |
| [ADR-SINDRI-02](../../Sindri/ADR/ADR-SINDRI-02.md) | Modelo Infrastructure Stamp como Unidade Atômica de Capacidade Regional               |
| [ADR-SINDRI-03](../../Sindri/ADR/ADR-SINDRI-03.md) | Stack do Sindri com Crossplane/Terraform, Cluster API e Prometheus Federation         |
| [ADR-SINDRI-04](../../Sindri/ADR/ADR-SINDRI-04.md) | Loop de Auto-Scaling Global baseado em Regional Capacity e Thresholds                 |
| [ADR-SINDRI-05](../../Sindri/ADR/ADR-SINDRI-05.md) | Pipeline de Provisionamento de Stamp em Fases (Infra, Dados, Bootstrap)               |
| [ADR-SINDRI-06](../../Sindri/ADR/ADR-SINDRI-06.md) | Stamp Rotation e Blue/Green para Atualização de Clusters Kubernetes                   |
| [ADR-SINDRI-08](../../Sindri/ADR/ADR-SINDRI-08.md) | Alta Disponibilidade Global do Sindri com Leader Election via YugabyteDB              |
| [ADR-SINDRI-09](../../Sindri/ADR/ADR-SINDRI-09.md) | Uso de CRDs InfrastructurePolicy e StampStatus como Contrato Declarativo com o Sindri |

## 🛡️ Svalinn (PKI Authority)

Autoridade de certificação e identidade de máquinas.

| ID                                                    | Título                                                                                             |
| :---------------------------------------------------- | :------------------------------------------------------------------------------------------------- |
| [ADR-SVALINN-01](../../Svalinn/ADR/ADR-SVALINN-01.md) | Svalinn como Autoridade Global de PKI e Base de Zero Trust no Bifrost                              |
| [ADR-SVALINN-02](../../Svalinn/ADR/ADR-SVALINN-02.md) | Uso de HashiCorp Vault como Motor de PKI com Shamir's Secret Sharing para Proteção de Chave Mestra |
| [ADR-SVALINN-03](../../Svalinn/ADR/ADR-SVALINN-03.md) | Hierarquia de Confiança com Root CA Offline e Intermediate CA no Vault                             |
| [ADR-SVALINN-04](../../Svalinn/ADR/ADR-SVALINN-04.md) | Validação Descentralizada de Certificados pelos Sidecars sem Dependência Online do Svalinn         |
| [ADR-SVALINN-05](../../Svalinn/ADR/ADR-SVALINN-05.md) | Onboarding de Dispositivo com Geração de Chaves em Secure Enclave e CSR Assinado pelo Svalinn      |
| [ADR-SVALINN-06](../../Svalinn/ADR/ADR-SVALINN-06.md) | Renovação Automática de Certificados Iniciada pelo SDK com Autenticação via mTLS Existente         |
| [ADR-SVALINN-07](../../Svalinn/ADR/ADR-SVALINN-07.md) | Fluxo Transacional Zero Trust com mTLS e Assinatura de Payload pelo SDK                            |
| [ADR-SVALINN-08](../../Svalinn/ADR/ADR-SVALINN-08.md) | Governança, Auditoria Multi-Regional e Revogação via CRL/OCSP Distribuídos                         |
| [ADR-SVALINN-09](../../Svalinn/ADR/ADR-SVALINN-09.md) | API de Gestão do Svalinn via gRPC/Protobuf (CertificateAuthority Service)                          |
| [ADR-SVALINN-02](../../Svalinn/ADR/ADR-SVALINN-02.md) | Uso de HashiCorp Vault como Motor de PKI com Shamir's Secret Sharing para Proteção de Chave Mestra |
| [ADR-SVALINN-03](../../Svalinn/ADR/ADR-SVALINN-03.md) | Hierarquia de Confiança com Root CA Offline e Intermediate CA no Vault                             |
| [ADR-SVALINN-04](../../Svalinn/ADR/ADR-SVALINN-04.md) | Validação Descentralizada de Certificados pelos Sidecars sem Dependência Online do Svalinn         |
| [ADR-SVALINN-05](../../Svalinn/ADR/ADR-SVALINN-05.md) | Onboarding de Dispositivo com Geração de Chaves em Secure Enclave e CSR Assinado pelo Svalinn      |
| [ADR-SVALINN-06](../../Svalinn/ADR/ADR-SVALINN-06.md) | Renovação Automática de Certificados Iniciada pelo SDK com Autenticação via mTLS Existente         |
| [ADR-SVALINN-08](../../Svalinn/ADR/ADR-SVALINN-08.md) | Governança, Auditoria Multi-Regional e Revogação via CRL/OCSP Distribuídos                         |
| [ADR-SVALINN-09](../../Svalinn/ADR/ADR-SVALINN-09.md) | API de Gestão do Svalinn via gRPC/Protobuf (CertificateAuthority Service)                          |

## 🌳 Yggdrasil (Data Mesh)

Data Mesh global e camada de persistência.

| ID                                                          | Título                                                                        |
| :---------------------------------------------------------- | :---------------------------------------------------------------------------- |
| [ADR-YGGDRASIL-01](../../Yggdrasil/ADR/ADR-YGGDRASIL-01.md) | Yggdrasil como Data Mesh Global baseado em Sidecar Data Plane                 |
| [ADR-YGGDRASIL-02](../../Yggdrasil/ADR/ADR-YGGDRASIL-02.md) | Adoção de YugabyteDB como Banco Distribuído e Topology Store Global           |
| [ADR-YGGDRASIL-03](../../Yggdrasil/ADR/ADR-YGGDRASIL-03.md) | Location Transparency através de Topologia gerenciada e Sidecar-Aware         |
| [ADR-YGGDRASIL-04](../../Yggdrasil/ADR/ADR-YGGDRASIL-04.md) | Read-Your-Own-Writes via Sidecar Projector e L1 Cache em Memória              |
| [ADR-YGGDRASIL-05](../../Yggdrasil/ADR/ADR-YGGDRASIL-05.md) | Segurança Zero-Trust no Data Plane com mTLS e Autenticação de Pod             |
| [ADR-YGGDRASIL-06](../../Yggdrasil/ADR/ADR-YGGDRASIL-06.md) | Smart Routing com Consciência de Tablet Leaders no YugabyteDB                 |
| [ADR-YGGDRASIL-07](../../Yggdrasil/ADR/ADR-YGGDRASIL-07.md) | Connection Pooling Inteligente no Sidecar para Proteger o Banco               |
| [ADR-YGGDRASIL-08](../../Yggdrasil/ADR/ADR-YGGDRASIL-08.md) | Banco em Kubernetes com YugabyteDB Operator e Local Persistent Volumes (NVMe) |
| [ADR-YGGDRASIL-09](../../Yggdrasil/ADR/ADR-YGGDRASIL-09.md) | Estratégia Multi-Stamp com Classificação de Dados e xCluster Replication      |
| [ADR-YGGDRASIL-10](../../Yggdrasil/ADR/ADR-YGGDRASIL-10.md) | Modelo CP/AP com Topologia Global Forte e Cópias Locais Assíncronas           |
| [ADR-YGGDRASIL-11](../../Yggdrasil/ADR/ADR-YGGDRASIL-11.md) | Stand-in Processing (SiP) com Buffer em Disco e StatefulSet para Resiliência  |
| [ADR-YGGDRASIL-12](../../Yggdrasil/ADR/ADR-YGGDRASIL-12.md) | Modelagem de Tabela de Journal com Chave Composta para Localidade de Dados    |
| [ADR-YGGDRASIL-13](../../Yggdrasil/ADR/ADR-YGGDRASIL-13.md) | Contratos gRPC Internos (EventStore e ContextLoader) entre Huginn e Sidecar   |
| [ADR-YGGDRASIL-14](../../Yggdrasil/ADR/ADR-YGGDRASIL-14.md) | Adoção de Rust para o Core Node (Consenso e Topologia)                        |
| [ADR-YGGDRASIL-15](../../Yggdrasil/ADR/ADR-YGGDRASIL-15.md) | Uso de RocksDB como Storage Engine Embutido                                   |
| [ADR-YGGDRASIL-16](../../Yggdrasil/ADR/ADR-YGGDRASIL-16.md) | Adoção de libp2p para Networking P2P Modular                                  |
| [ADR-YGGDRASIL-17](../../Yggdrasil/ADR/ADR-YGGDRASIL-17.md) | Consenso Proof-of-Stake (PoS) Determinístico                                  |
| [ADR-YGGDRASIL-18](../../Yggdrasil/ADR/ADR-YGGDRASIL-18.md) | Regra de Fork Choice LMD-GHOST                                                |
| [ADR-YGGDRASIL-19](../../Yggdrasil/ADR/ADR-YGGDRASIL-19.md) | Adoção de Go para o Core Node (Unificação de Stack)                           |
