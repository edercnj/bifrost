# 🌱 Vanir — Mapa de Serviços, Operadores e Componentes

## 1. Visão Geral

O **Vanir** é o sistema de **Lifecycle Management & Growth** do Bifrost. Ele opera em um **Management Stamp** dedicado e é responsável pelo cadastro, validação e gestão do ciclo de vida de Merchants, Devices, Users e Parceiros.

Este mapa detalha os componentes de Workflow, Persistência e Integração.

---

## 2. Serviços e Workers a serem criados

| Nome Técnico Sugerido   | Tipo              | Stack             | Responsabilidade                                                   | Origem     | Observações                        |
| :---------------------- | :---------------- | :---------------- | :----------------------------------------------------------------- | :--------- | :--------------------------------- |
| `vanir-api`             | **Service** (API) | Go 1.21+          | API REST/gRPC para Portais e Integrações. Inicia Workflows.        | `Vanir.md` | Stateless. Escala horizontalmente. |
| `vanir-workflow-worker` | **Worker**        | Go / Temporal SDK | Executa as atividades dos Workflows (KYC, Validação, Notificação). | `Vanir.md` | Mantém estado no Temporal Server.  |

---

## 3. Operadores, CRDs e Infra Declarativa

| Nome do Operador    | CRDs Gerenciados  | Escopo    | Origem   | Descrição                                                              |
| :------------------ | :---------------- | :-------- | :------- | :--------------------------------------------------------------------- | --- |
| `temporal-operator` | `TemporalCluster` | Namespace | Temporal | Gerencia o cluster do Temporal (History, Matching, Frontend Services). |     |

---

## 4. Databases, Schemas e Storage

| Nome Lógico       | Tipo               | Engine                 | Papel                                                                       | Origem     | Observações                   |
| :---------------- | :----------------- | :--------------------- | :-------------------------------------------------------------------------- | :--------- | :---------------------------- | --- |
| `vanir-core-db`   | **Relational DB**  | YugabyteDB (YSQL)      | Armazena dados cadastrais complexos, hierarquias e histórico de alterações. | `Vanir.md` | Substitui o PostgreSQL.       |
| `temporal-store`  | **Event Store**    | Cassandra / PostgreSQL | Armazena o histórico de execução dos Workflows.                             | `Vanir.md` | Gerenciado pelo Temporal.     |     |
| `yugabyte-global` | **Distributed DB** | YugabyteDB (YCQL/YSQL) | Recebe a réplica otimizada dos dados para consumo dos Stamps.               | `Vanir.md` | Apenas leitura para o Huginn. |

---

## 5. Tópicos, Filas e Event Streams

| Tópico / Subject           | Tipo      | Sistema      | Produtores              | Consumidores     | Origem                                                     |
| :------------------------- | :-------- | :----------- | :---------------------- | :--------------- | :--------------------------------------------------------- | --- |
| `vanir.merchant.lifecycle` | **Event** | Kafka / NATS | `vanir-workflow-worker` | `mimir-ingestor` | Eventos de mudança de estado (Created, Approved, Blocked). |
| `vanir.device.lifecycle`   | **Event** | Kafka / NATS | `vanir-workflow-worker` | `mimir-ingestor` | Eventos de ativação/desativação de terminais.              |     |

---

## 6. SDKs e Bibliotecas Internas

| Nome da Lib       | Linguagem | Propósito                                                            | Origem     |
| :---------------- | :-------- | :------------------------------------------------------------------- | :--------- |
| `vanir-client-go` | Go        | SDK gRPC para outros serviços internos iniciarem workflows no Vanir. | `Vanir.md` |

---

## 7. Infraestrutura de Suporte (Dependencies)

| Componente   | Tipo    | Papel    | Origem                                                            | Observações |
| :----------- | :------ | :------- | :---------------------------------------------------------------- | :---------- | ------------------- |
| `keycloak`   | **IdP** | Keycloak | Autenticação de usuários administrativos e lojistas.              | `Vanir.md`  |                     |
| `svalinn-ca` | **PKI** | Svalinn  | Emissão de certificados e chaves para Devices durante a ativação. | `Vanir.md`  | Integração crítica. |

---

## 8. Diagramas Necessários

1.  **Workflow de Onboarding:** API -> Temporal -> KYC -> Yugabyte Global.
2.  **Pipeline de Replicação:** Yugabyte Global -> xCluster -> Yugabyte Local.

---

## 9. Alterações necessárias no arquivo de arquitetura

- [ ] **Definir Modelo de Dados Canônico:** Especificar o JSON Schema dos eventos de lifecycle.
- [ ] **SLA de Replicação:** Definir o tempo máximo aceitável para um novo merchant aparecer no Huginn.
