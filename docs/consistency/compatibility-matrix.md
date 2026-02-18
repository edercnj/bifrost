# Bifrost Compatibility Matrix

Este documento define a matriz de compatibilidade entre os componentes da plataforma Bifrost e padroniza o _Stack Tecnológico_ para a versão **3.0.0 (Bifrost Chain Architecture)**.

---

## 1. Matriz de Compatibilidade de Componentes

Todos os componentes operam no esquema de versionamento semântico, mas a compatibilidade é garantida por "Linhas de Prescrição" (Release Trains). A linha atual é **v3.0**.

| Componente             | Versão Atual | Compatível Com                            | Observações                                      |
| :--------------------- | :----------- | :---------------------------------------- | :----------------------------------------------- |
| **Bifrost (Platform)** | **3.0.0**    | Todos v3.0                                | Define o contrato global da arquitetura.         |
| **Huginn**             | **3.0.0**    | Muninn v3.0, Yggdrasil v3.0, Forseti v3.0 | Requer Sidecar v3.0 para operações ledger.       |
| **Muninn SDK**         | **3.0.0**    | Huginn v3.0, Heimdall v3.0                | Compatibilidade backward com v2.x (via Adapter). |
| **Yggdrasil**          | **3.0.0**    | Bifrost v3.0, Vanir v3.0, Sindri v3.0     | Introduziu immuDB e Merkle Proofs.               |
| **Heimdall**           | **3.0.0**    | Muninn v3.0, Brokkr v3.0                  | Formato do mapa de topologia v3.                 |
| **Vanir**              | **3.0.0**    | Sindri v3.0, Stamps v3.0                  | Fonte da verdade para Placement Rules.           |
| **Forseti**            | **3.0.0**    | Huginn v3.0, Yggdrasil v3.0               | Dependentes do novo formato de Ledger.           |
| **Svalinn**            | **3.0.0**    | Todos (mTLS Providers)                    | Emissor de identidades SPIFFE.                   |

> **Regra de Ouro:** Componentes na mesma linha de compatibilidade (v3.0) DEVEM ser capazes de se comunicar sem quebras de contrato.

---

## 2. Padronização de Tech Stack (Golden Path)

Para garantir operabilidade e fácil manutenção, o stack tecnológico é estritamente padronizado.

### 2.1 Backend Core (Control & Data Plane)

| Tecnologia     | Versão Padronizada     | Aplicabilidade                                 |
| :------------- | :--------------------- | :--------------------------------------------- |
| **Java**       | **21 (LTS)**           | Linguagem padrão para todos os microsserviços. |
| **Quarkus**    | **3.17.2**             | Framework Runtime (Native/JVM).                |
| **Build Tool** | **Maven 3.9+**         | Gestão de dependências.                        |
| **Container**  | **Distroless Java 21** | Imagem base Docker segura.                     |

### 2.2 Bancos de Dados e Persistência

| Tecnologia     | Versão           | Função                                         |
| :------------- | :--------------- | :--------------------------------------------- |
| **YugabyteDB** | **2.20.2**       | World State (SQL Distribuído / Cassandra API). |
| **immuDB**     | **1.5.0**        | Ledger Imutável (Cryptographic Audit).         |
| **MinIO**      | **RELEASE.2024** | Object Storage (Mapas, Documentos, Logs).      |

### 2.3 Mensageria e Caching

| Tecnologia      | Versão     | Função                                        |
| :-------------- | :--------- | :-------------------------------------------- |
| **RabbitMQ**    | **3.13.6** | Event Bus Assíncrono (AMQP 0.9.1).            |
| **DragonflyDB** | **1.21.1** | Cache L2 (Redis Compatible). Substitui Redis. |
| **Caffeine**    | **3.1.8**  | Cache L1 (In-memory JVM).                     |

### 2.4 Protocolos e Segurança

| Protocolo    | Padrão                   | Uso                                           |
| :----------- | :----------------------- | :-------------------------------------------- |
| **gRPC**     | **HTTP/2 + Protobuf v3** | Comunicação Leste-Oeste (Service-to-Service). |
| **mTLS**     | **TLS 1.3**              | Autenticação Mútua Obrigatória (Zero Trust).  |
| **ISO 8583** | **1987 / 1993**          | Comunicação com Adquirentes/Bandeiras.        |
| **OIDC**     | **OpenID Connect**       | Autenticação de Usuários (Backoffice).        |

---

## 3. Matriz de Suporte a Clientes (Muninn SDK)

| Plataforma      | Linguagem       | Versão Mínima OS    | Suporte |
| :-------------- | :-------------- | :------------------ | :------ |
| **Android**     | Kotlin          | Android 10 (API 29) | Tier 1  |
| **iOS**         | Swift           | iOS 15.0            | Tier 1  |
| **POS (Linux)** | C++17           | Linux Kernel 4.4+   | Tier 1  |
| **Web**         | TypeScript/WASM | Browsers Modernos   | Tier 2  |
