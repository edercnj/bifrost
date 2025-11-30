# Planejamento de Histórias de Usuário: Bifrost Infrastructure

**Baseado em:** `docs/architecture/Bifrost/Bifrost.md`
**Versão da Arquitetura:** 2.2.0 (Audit-Remediation)

---

## 1. Inventário de Funcionalidades (Scope)

O escopo cobre a infraestrutura fundamental (Foundation) necessária para que os componentes funcionais (Huginn, Heimdall, etc.) possam rodar.

### 1.1. Base Infrastructure (IaC)

- **[INFRA-01]** Provisionamento de VPC e Rede (Subnets, NAT, Firewalls).
- **[INFRA-02]** Provisionamento de Clusters Kubernetes (Stamps).
- **[INFRA-03]** Configuração de Ingress Controllers e Load Balancers.

### 1.2. Data Plane Infrastructure

- **[INFRA-04]** Deploy do YugabyteDB Operator e Cluster Global.
- **[INFRA-05]** Deploy do RabbitMQ Cluster (Event Bus).
- **[INFRA-06]** Deploy do Dragonfly (Cache L2).
- **[INFRA-07]** Deploy do MinIO (Object Storage).

### 1.3. Security Foundation

- **[INFRA-08]** Instalação e Configuração do HashiCorp Vault.
- **[INFRA-09]** Setup do Cert-Manager e Integração com Vault (PKI).
- **[INFRA-10]** Deploy do Keycloak (IdP) e Realms.

### 1.4. Observability Stack

- **[INFRA-11]** Stack de Métricas (Prometheus Operator + Thanos).
- **[INFRA-12]** Stack de Logs (Loki + Fluentbit).
- **[INFRA-13]** Stack de Tracing (Tempo/Jaeger + OTel Collector).

### 1.5. Developer Experience

- **[INFRA-14]** Pipeline de Publicação de Contratos (Protobuf).
- **[INFRA-15]** CLI Tool (`bifrost-cli`) para SREs.

---

## 2. Agrupamento em Epics (Lotes)

### Epic 1: Foundation & Networking (Terraform)

_Foco: O "chão de fábrica". Rede e Compute onde tudo vai rodar._

- **US-BIF-01:** Provisionamento de VPC Multi-Region
- **US-BIF-02:** Provisionamento de K8s Clusters (Stamps)
- **US-BIF-03:** Ingress e Service Mesh (Linkerd/Istio)

### Epic 2: Data & State Infrastructure (Helm/Operators)

_Foco: Persistência e Mensageria._

- **US-BIF-04:** YugabyteDB Global Cluster
- **US-BIF-05:** RabbitMQ Event Bus
- **US-BIF-06:** Object Storage (MinIO)

### Epic 3: Security & Identity

_Foco: Zero Trust e Gestão de Segredos._

- **US-BIF-07:** Vault & Secret Management
- **US-BIF-08:** PKI Infrastructure (Cert-Manager)
- **US-BIF-09:** Identity Provider (Keycloak)

### Epic 4: Observability Platform

_Foco: Visibilidade total._

- **US-BIF-10:** Metrics Stack (Prometheus/Thanos)
- **US-BIF-11:** Logs & Tracing Stack (Loki/Tempo)

### Epic 5: Developer Experience (DevExp)

_Foco: Ferramentas para acelerar o desenvolvimento._

- **US-BIF-13:** Global CI/CD Pipelines
- **US-BIF-14:** Repositório Central de Contratos (`bifrost-proto`)
- **US-BIF-15:** Biblioteca Base (`bifrost-go-common`)

### Epic 6: Global Services & Backoffice

_Foco: Ferramentas de gestão para humanos._

- **US-BIF-16:** Bifrost CLI Tool
- **US-BIF-17:** Console BFF
- **US-BIF-18:** Admin Portal (Frontend)

### Epic 7: Advanced Data & Security

_Foco: Cache e Acesso Seguro._

- **US-BIF-11:** Dragonfly Cache (L2)
- **US-BIF-12:** Teleport Bastion Access
- **US-BIF-19:** Global Meta Schema Definition

---

## 3. Roadmap Incremental

1.  **Sprint 0 (Foundation):** Epic 1 & 3 - Rede, K8s e Segurança Básica.
2.  **Sprint 1 (Data):** Epic 2 - Bancos e Filas prontos para receber aplicações.
3.  **Sprint 2 (Ops):** Epic 4 - Observabilidade para monitorar o deploy das apps.

---

## 4. Índice de Histórias (Arquivos)

| ID            | Título              | Epic          | Arquivo                                                 |
| :------------ | :------------------ | :------------ | :------------------------------------------------------ |
| **US-BIF-01** | VPC Provisioning    | Foundation    | `docs/stories/Bifrost/US-BIF-01-vpc-provisioning.md`    |
| **US-BIF-02** | K8s Stamp           | Foundation    | `docs/stories/Bifrost/US-BIF-02-k8s-stamp.md`           |
| **US-BIF-03** | Ingress Controller  | Foundation    | `docs/stories/Bifrost/US-BIF-03-ingress-controller.md`  |
| **US-BIF-04** | YugabyteDB Cluster  | Data          | `docs/stories/Bifrost/US-BIF-04-yugabytedb-cluster.md`  |
| **US-BIF-05** | RabbitMQ Setup      | Data          | `docs/stories/Bifrost/US-BIF-05-rabbitmq-setup.md`      |
| **US-BIF-06** | MinIO Storage       | Data          | `docs/stories/Bifrost/US-BIF-06-minio-storage.md`       |
| **US-BIF-07** | Vault Setup         | Security      | `docs/stories/Bifrost/US-BIF-07-vault-setup.md`         |
| **US-BIF-08** | Cert-Manager PKI    | Security      | `docs/stories/Bifrost/US-BIF-08-cert-manager-pki.md`    |
| **US-BIF-09** | Keycloak IdP        | Security      | `docs/stories/Bifrost/US-BIF-09-keycloak-idp.md`        |
| **US-BIF-10** | Observability Stack | Observability | `docs/stories/Bifrost/US-BIF-10-observability-stack.md` |
| **US-BIF-11** | Dragonfly Cache     | Data          | `docs/stories/Bifrost/US-BIF-11-dragonfly-cache.md`     |
| **US-BIF-12** | Teleport Bastion    | Security      | `docs/stories/Bifrost/US-BIF-12-teleport-bastion.md`    |
| **US-BIF-13** | Global CI/CD        | DevExp        | `docs/stories/Bifrost/US-BIF-13-global-cicd.md`         |
| **US-BIF-14** | Proto Repository    | DevExp        | `docs/stories/Bifrost/US-BIF-14-proto-repository.md`    |
| **US-BIF-15** | Common Library      | DevExp        | `docs/stories/Bifrost/US-BIF-15-common-library.md`      |
| **US-BIF-16** | Bifrost CLI         | Global Svcs   | `docs/stories/Bifrost/US-BIF-16-bifrost-cli.md`         |
| **US-BIF-17** | Console BFF         | Global Svcs   | `docs/stories/Bifrost/US-BIF-17-console-bff.md`         |
| **US-BIF-18** | Admin Portal        | Global Svcs   | `docs/stories/Bifrost/US-BIF-18-admin-portal.md`        |
| **US-BIF-19** | Global Meta Schema  | Data          | `docs/stories/Bifrost/US-BIF-19-global-meta-schema.md`  |
