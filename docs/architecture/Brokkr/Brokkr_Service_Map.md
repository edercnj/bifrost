# 🔨 Brokkr — Mapa de Serviços, Operadores e Componentes

## 1. Visão Geral

O **Brokkr** é o **Local Operator** da plataforma. Ele roda dentro de cada Infrastructure Stamp e é responsável pelo ciclo de vida das Células de Negócio Unificadas (UBCs). Ele implementa a lógica de **Mitose** (auto-scaling horizontal) e **Self-Healing**.

Este mapa detalha o operador Kubernetes e os recursos customizados (CRDs) que ele gerencia.

---

## 2. Serviços e Sidecars a serem criados

| Nome Técnico Sugerido   | Tipo                      | Stack                  | Responsabilidade                                                                                                                            | Origem             | Observações                                          |
| :---------------------- | :------------------------ | :--------------------- | :------------------------------------------------------------------------------------------------------------------------------------------ | :----------------- | :--------------------------------------------------- |
| `brokkr-operator`       | **Operator** (Deployment) | Go 1.21+ / Kubebuilder | Loop de reconciliação que monitora CRDs `UnifiedBusinessCell` e `CellAutoscaler`. Cria namespaces, deployments e bancos para novas células. | `ADR-02`, `ADR-05` | Deve rodar com privilégios de ClusterAdmin no Stamp. |
| `brokkr-metrics-server` | **Service** (Sidecar/Lib) | Go                     | Expõe métricas customizadas de operação do Brokkr (ex.: `mitosis_duration_seconds`, `cell_creation_errors`) para o Prometheus.              | `ADR-04`           | Geralmente embutido no binário do Operator.          |

---

## 3. Operadores, CRDs e Infra Declarativa

| Nome do Operador  | CRDs Gerenciados            | Escopo     | Origem   | Descrição                                                                                                                 |
| :---------------- | :-------------------------- | :--------- | :------- | :------------------------------------------------------------------------------------------------------------------------ |
| `brokkr-operator` | `UnifiedBusinessCell` (UBC) | Namespaced | `ADR-09` | Representa uma Célula (Huginn + Yggdrasil Sidecar + DB User). O Spec define o tamanho e versão; o Status reflete a saúde. |
| `brokkr-operator` | `CellAutoscaler`            | Cluster    | `ADR-09` | Define políticas de escala (thresholds de TPS/CPU) e limites do Stamp (`maxCells`).                                       |

---

## 4. Databases, Schemas e Storage

| Nome Lógico         | Tipo         | Engine       | Papel                                                                                   | Origem   | Observações                                                                                   |
| :------------------ | :----------- | :----------- | :-------------------------------------------------------------------------------------- | :------- | :-------------------------------------------------------------------------------------------- |
| `yugabyte-operator` | **Operator** | K8s Operator | Gerencia a criação de usuários e databases dentro do cluster YugabyteDB local do Stamp. | `ADR-05` | O Brokkr interage com este operador (ou diretamente via SQL) para provisionar schemas de UBC. |

---

## 5. Tópicos, Filas e Event Streams

| Tópico / Subject     | Tipo      | Sistema  | Produtores        | Consumidores                              | Origem   |
| :------------------- | :-------- | :------- | :---------------- | :---------------------------------------- | :------- | ------------------------------------------------------------------------- |
| `brokkr.cell.events` | **Event** | RabbitMQ | `brokkr-operator` | `heimdall-publisher`, `sindri-controller` | `ADR-05` | Notifica criação/remoção de células para atualização de topologia global. |

---

## 6. SDKs e Bibliotecas Internas

_O Brokkr é um componente de infraestrutura e não possui SDKs clientes._

---

## 7. Infraestrutura de Suporte (Dependencies)

| Componente           | Tipo           | Papel                | Origem                                                                                                                                                                                                                    | Observações |
| :------------------- | :------------- | :------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | :---------- | ----------------------------------------------------------------- |
| `prometheus`         | **Service**    | Prometheus (HA Pair) | **Metrics Source:** O Brokkr consulta o Prometheus para decidir quando escalar (Mitose). <br> **Resiliência:** Deve rodar em par (HA) por Stamp. Se falhar, o Brokkr entra em modo _Fail Static_ (mantém células atuais). | `ADR-04`    | Deve ter regras de retenção e scraping configuradas para as UBCs. |
| `ingress-controller` | **Controller** | Nginx / Istio        | **Routing:** O Brokkr cria regras de Ingress para expor os serviços gRPC/HTTP das novas UBCs.                                                                                                                             | `ADR-05`    |                                                                   |

---

## 8. Diagramas Necessários

### Loop de Reconciliação (CRD → Recursos)

```mermaid
flowchart LR
    API["K8s API Server"]
    Reconcile["Brokkr Reconciler"]
    UBC["UnifiedBusinessCell CR"]
    K8sObj["Deploy/Service/Ingress"]
    YB["Yugabyte (Schema/User)"]
    Status["Status Update"]

    API -- "Watch UBC" --> Reconcile
    Reconcile -- "Read Spec" --> UBC
    Reconcile -- "Apply" --> K8sObj
    Reconcile -- "Provision" --> YB
    Reconcile -- "Update" --> Status
    Status -- "Patch Status" --> API
```

### Fluxo de Mitose (Autoscale)

```mermaid
flowchart LR
    Prom["Prometheus"]
    Brokkr["Brokkr Operator"]
    CRD["Create UBC CR"]
    Pipeline["Provision Resources"]
    Heimdall["Heimdall Publisher"]

    Prom -- "Alert TPS/CPU" --> Brokkr
    Brokkr -- "Check quotas/cooldown" --> Brokkr
    Brokkr -- "Create" --> CRD
    Brokkr -- "Forge Namespace/Deploy/DB" --> Pipeline
    Pipeline -- "CellUp event" --> Heimdall
```

---

## 9. Alterações necessárias no arquivo de arquitetura

- [ ] **Definir Schema do CRD:** Documentar os campos exatos de `UnifiedBusinessCell` e `CellAutoscaler` (Spec e Status).
- [ ] **Detalhar Permissões RBAC:** Listar quais recursos o Brokkr precisa acessar (Secrets, StatefulSets, Services, Yugabyte).
