# 🏗️ Sindri — Mapa de Serviços, Operadores e Componentes

## 1. Visão Geral

O **Sindri** é o **Global Infrastructure Provisioner** da plataforma. Ele opera no nível de Control Plane Global, orquestrando a criação física de **Infrastructure Stamps** (VPC, K8s, Yugabyte) em múltiplos provedores de nuvem.

Este mapa detalha os controladores e ferramentas de infraestrutura declarativa que compõem o Sindri.

---

## 2. Serviços e Sidecars a serem criados

| Nome Técnico Sugerido | Tipo                     | Stack    | Responsabilidade                                                                                                 | Origem             | Observações                                                    |
| :-------------------- | :----------------------- | :------- | :--------------------------------------------------------------------------------------------------------------- | :----------------- | :------------------------------------------------------------- |
| `sindri-controller`   | **Service** (Deployment) | Go 1.21+ | Loop de controle global. Monitora capacidade regional, decide scaling e orquestra pipelines de criação de Stamp. | `ADR-01`, `ADR-04` | Roda em cluster de gestão. Usa Leader Election via YugabyteDB. |
| `sindri-api`          | **Service** (Deployment) | Go 1.21+ | API de Gestão para SREs (CLI/Portal). Permite aplicar `InfrastructurePolicy` e forçar rotação de Stamps.         | `ADR-09`           | Pode ser embutido no controller ou separado.                   |

---

## 3. Operadores, CRDs e Infra Declarativa

| Nome do Operador     | CRDs Gerenciados                    | Escopo | Origem   | Descrição                                                                                                            |
| :------------------- | :---------------------------------- | :----- | :------- | :------------------------------------------------------------------------------------------------------------------- |
| `crossplane`         | `CompositeResourceDefinition` (XRD) | Global | `ADR-03` | Abstração de recursos de nuvem (VPC, Subnet, NAT). O Sindri aplica manifestos Crossplane para criar a base do Stamp. |
| `cluster-api` (CAPI) | `Cluster`, `MachineDeployment`      | Global | `ADR-03` | Gerencia o ciclo de vida dos clusters Kubernetes dos Stamps.                                                         |
| `sindri-operator`    | `InfrastructurePolicy`, `Stamp`     | Global | `ADR-09` | _Implícito:_ O próprio `sindri-controller` atua como operador desses CRDs customizados.                              |

---

## 4. Databases, Schemas e Storage

| Nome Lógico          | Tipo               | Engine              | Papel                                                                            | Origem   | Observações                                  |
| :------------------- | :----------------- | :------------------ | :------------------------------------------------------------------------------- | :------- | :------------------------------------------- |
| `sindri-state-store` | **Object Storage** | S3 / GCS            | Armazena o estado do Terraform/Crossplane e logs de execução de provisionamento. | `ADR-08` | Crítico para Disaster Recovery.              |
| `sindri-lease-table` | **Database**       | YugabyteDB (Global) | Tabela para Leader Election (`sindri_leader_lease`) e metadados leves de Stamps. | `ADR-08` | Usa o cluster global compartilhado (Tier 2). |

---

## 5. Tópicos, Filas e Event Streams

| Tópico / Subject         | Tipo      | Sistema  | Produtores          | Consumidores                | Origem   |
| :----------------------- | :-------- | :------- | :------------------ | :-------------------------- | :------- | ---------------------------------------------------- |
| `sindri.stamp.lifecycle` | **Event** | RabbitMQ | `sindri-controller` | `heimdall-publisher`, Audit | `ADR-05` | Notifica quando um Stamp está `READY` ou `DRAINING`. |

---

## 6. SDKs e Bibliotecas Internas

| Nome da Lib        | Linguagem | Propósito                                                             | Origem   |
| :----------------- | :-------- | :-------------------------------------------------------------------- | :------- |
| `sindri-go-client` | Go        | Client para interagir com a API do Sindri e manipular CRDs de Policy. | `ADR-09` |

---

## 7. Infraestrutura de Suporte (Dependencies)

| Componente       | Tipo        | Papel  | Origem                                                                                      | Observações        |
| :--------------- | :---------- | :----- | :------------------------------------------------------------------------------------------ | :----------------- | ------------------------------------------- |
| `thanos-querier` | **Service** | Thanos | **Global Metrics:** Agrega métricas de todos os Stamps para cálculo de capacidade regional. | `ADR-03`, `ADR-04` | Fonte de dados para o Autoscaler do Sindri. |

---

## 8. Diagramas Necessários

### Máquina de Estados de Stamp

```mermaid
stateDiagram-v2
    [*] --> PROVISIONING
    PROVISIONING --> DATA_READY : Infra criada
    DATA_READY --> BOOTSTRAPPING : Base Apps (Brokkr, Ingress)
    BOOTSTRAPPING --> READY : Health OK
    READY --> DRAINING : Rotation/Decom
    DRAINING --> DESTROYED : UBC Count = 0
    DESTROYED --> [*]
```

### Fluxo de Auto-Scaling

```mermaid
flowchart LR
    Thanos["Thanos Metrics"]
    Sindri["Sindri Controller"]
    Crossplane["Crossplane"]
    CAPI["Cluster API"]
    Stamp["New Stamp"]
    Brokkr["Brokkr"]

    Thanos -- "Capacidade > threshold" --> Sindri
    Sindri -- "Criar VPC/Infra" --> Crossplane
    Sindri -- "Criar Cluster" --> CAPI
    CAPI -- "Cluster pronto" --> Sindri
    Sindri -- "Instala Base Apps" --> Stamp
    Stamp -- "Deploy Brokkr" --> Brokkr
```

---

## 9. Alterações necessárias no arquivo de arquitetura

- [ ] **Detalhar integração com Crossplane:** Explicar quais Providers (AWS, GCP, Azure) serão suportados inicialmente.
- [ ] **Refinar Tabela de CRDs:** Documentar a estrutura exata do `InfrastructurePolicy`.
