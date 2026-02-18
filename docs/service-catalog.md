# Bifrost Service Catalog

| Componente    | Tipo     | Linguagem | Framework    | Banco de Dados      | Responsabilidade                               |
| :------------ | :------- | :-------- | :----------- | :------------------ | :--------------------------------------------- |
| **Huginn**    | Service  | Java 21   | Quarkus      | YugabyteDB          | Transaction Orchestration, Payment Logic       |
| **Muninn**    | SDK      | Polyglot  | N/A          | SQLite (Journal)    | Smart Routing (CSLB), Offline Capabilities     |
| **Heimdall**  | Service  | Java 21   | Quarkus      | MinIO (Mapas)       | Network Discovery, Topology Distribution       |
| **Yggdrasil** | Service  | Java 21   | Quarkus      | YugabyteDB + immuDB | Data Grid, Ledger, Sidecar Proxy               |
| **Vanir**     | Service  | Java 21   | Quarkus      | YugabyteDB          | Master Data Management, Placement Engine       |
| **Svalinn**   | Service  | Java 21   | Quarkus      | Vault (Internal)    | PKI Authority, mTLS Identity, Consensus        |
| **Forseti**   | Service  | Java 21   | Quarkus      | YugabyteDB          | Financial Settlement, Clearing, Reconciliation |
| **Mimir**     | Service  | Java 21   | Quarkus      | Dragonfly (Cache)   | Protocol Parameters (BIN, EMV, CAPK)           |
| **Sindri**    | Operator | Go 1.22   | Operator SDK | Kubernetes API      | Infrastructure Provisioning (Global Stamps)    |
| **Brokkr**    | Operator | Go 1.22   | Operator SDK | Kubernetes API      | Application Scaling (Local Cells)              |
| **Bifrost**   | Solution | N/A       | N/A          | N/A                 | Platform Governance, Architecture Spec         |

## Tech Stack Global

- **Runtime:** Java 21 (Temurin)
- **Framework:** Quarkus 3.17.2
- **Operators:** Go 1.22 + Controller Runtime
- **Database:** YugabyteDB 2.20.x
- **Ledger:** immuDB 1.9.x
- **Cache:** Dragonfly 1.x
- **Messaging:** RabbitMQ 3.13.x
- **Storage:** MinIO
- **Security:** HashiCorp Vault + SPIRE
