---
id: sindri-controller
title: Sindri Controller (Architect)
type: Component-Architecture
version: 3.0.0
compatibility: ["sindri-v3.0"]
tech_stack: ["Go 1.22", "Kubernetes Client"]
domain: Infrastructure-Controller
owners: ["Bifrost DevOps Team"]
status: Final
---

## 1. Visão Geral

**Sindri Controller** é o "Arquiteto". Enquanto o Core sabe "como" criar, o
Controller decide "quando" e "onde" criar ou destruir Stamps, baseando-se em
métricas de capacidade global.

## 1. Arquitetura Interna

O Controller roda um loop de controle infinito monitorando a saturação global.

### 1.1 Visão Modular

```mermaid
flowchart TD
    subgraph Sindri_Arch ["Sindri Controller"]
        Watcher[Capacity Watcher]
        Scaler[Scale Decision Engine]
        Rebalancer[Load Rebalancer]

        Watcher -- "Query Metrics" --> Thanos[Thanos/Prometheus]
        Watcher -- "Saturação > 80%" --> Scaler

        Scaler -- "Trigger: Create Stamp" --> SindriAPI
        Rebalancer -- "Trigger: Drain Stamp" --> BifrostOps

        Scaler -.-> WorkQueue[("WorkQueue\n(Rate Limited)")]
    end
```

### 1.2 Máquina de Estados do Stamp

O Controller gerencia o ciclo de vida macro dos Stamps:

1. **Provisioning**: Criando recursos de nuvem (via Core).
2. **Bootstrapping**: Instalando serviços base (Yugabyte, Kafka).
3. **Ready**: Aceitando Células (Brokkr pode agendar aqui).
4. **Capped**: Cheio (mas saudável). Não aceita novas Células.
5. **Draining**: Evacuando workload.
6. **Terminated**: Destruído.

### 1.3 Leader Election Distribuída

Para evitar condições de corrida (split-brain) ao gerenciar infraestrutura, o
Sindri Controller usa um **Lock Distribuído** baseado em Banco de Dados (devido
à natureza multi-região/multi-cluster):

- **Tabela**: `sindri_leader_lease` (Global YugabyteDB).
- **Mecanismo**: `SELECT ... FOR UPDATE` com heartbeat a cada 5s.
- **Failover**: Se o líder não renovar em 15s, um secundário assume.

### 1.4 Loop de Reconciliação

```mermaid
flowchart LR
    Metrics[Watch Metrics] --> Diff{Diff State}
    Diff -- "Needs Scale" --> Plan[Plan Action]
    Plan --> Exec[Execute Terraform/K8s]
    Exec --> Verify[Verify Health]
    Verify --> Sleep[Sleep 30s]
    Sleep --> Metrics

    Diff -- "Balanced" --> Sleep
```

---

## 2. Lógica de Auto-Scaling

### 2.1 Scale-Out (Expansão)

- **Gatilho**: Média de carga global > 70% ou Falha em Região.
- **Ação**: Provisiona novo Stamp na mesma região (ou região de falha).

### 2.2 Scale-In (Contração)

- **Gatilho**: Média de carga global < 30% E Hora do dia permite (Janela de
  Manutenção).
- **Ação**: Seleciona Stamp mais vazio, marca como `Draining`, move Células e
  destrói.

---

## 3. Configuração

| Variável                | Tipo | Padrão | Descrição              |
| :---------------------- | :--- | :----- | :--------------------- |
| `MIN_STAMPS_PER_REGION` | Int  | `2`    | Redundância Mínima     |
| `MAX_STAMPS_PER_REGION` | Int  | `10`   | Teto de Custo          |
| `REGION_WHITELIST`      | List | `all`  | Onde é permitido criar |

---

## 4. Observabilidade

| Nome da Métrica              | Tipo  | Descrição                     |
| :--------------------------- | :---- | :---------------------------- |
| `sindri_global_capacity_pct` | Gauge | Saturação média               |
| `sindri_active_stamps`       | Gauge | Contagem de Stamps por região |
