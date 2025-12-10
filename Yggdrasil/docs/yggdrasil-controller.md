# Yggdrasil Controller (The Brain)

**Nome Técnico:** `yggdrasil-controller`
**Tipo:** Control Plane Orchestrator
**Tech Stack:** Go 1.22, Leader Election (K8s), gRPC

## 1. Visão Geral

O **Yggdrasil Controller** é o orquestrador que governa a escrita na topologia. Diferente da _API_ (que é leitura), o Controller é o único componente autorizado a alterar o estado do mundo (criar Stamps, mover Tenants, alterar Shards), garantindo consistência sequencial.

## 2. Responsabilidades

1. **Epoch Authority:** Gerar e validar versões da topologia (`topology_epoch`).
2. **Conflict Resolution:** Impedir overlapping de Shards ou duplicidade de nomes de Stamps.
3. **Validation:** Garantir que novos Stamps provisionados pelo Sindri atendam aos requisitos antes de entrarem no catálogo.

### 2.1 Distinção Arquitetural (Filosofia)

Para evitar confusão com outros componentes, adotamos a divisão **Legislativo vs Executivo**:

| Componente     | Papel                         | Analogia                | Responsabilidade                                                                                                  |
| :------------- | :---------------------------- | :---------------------- | :---------------------------------------------------------------------------------------------------------------- |
| **Controller** | **Legislativo** (Rule Maker)  | _Engenheiro de Tráfego_ | Define ONDE os dados devem morar. Cria as regras de Sharding e Topologia. Atua no "Cold Path" (Deploy/Rebalance). |
| **Sidecar**    | **Executivo** (Rule Executor) | _Motorista / GPS_       | Segue as regras definidas. Leva o dado até o destino. Atua no "Hot Path" (Transação em Tempo Real).               |

> **Em resumo:** O Controller **escreve o mapa**. O Sidecar **lê e navega pelo mapa**.

## 3. Arquitetura Interna

O Controller utiliza o padrão de **Leader Election** do Kubernetes para garantir que apenas uma instância ativa processe escritas por vez (Active-Passive).

### 3.1 Máquina de Estados de Epoch

```mermaid
stateDiagram-v2
    [*] --> DRAFT: Proposta
    DRAFT --> VALIDATING: Check Conflitos
    VALIDATING --> COMMITTED: Persistência OK
    VALIDATING --> REJECTED: Conflito
    COMMITTED --> PUBLISHING: Notificação
    PUBLISHING --> ACTIVE: Disponível
    ACTIVE --> [*]
```

### 3.1 Máquina de Estados de Epoch

```mermaid
stateDiagram-v2
    [*] --> DRAFT: Proposta
    DRAFT --> VALIDATING: Check Conflitos
    VALIDATING --> COMMITTED: Persistência OK
    VALIDATING --> REJECTED: Conflito
    COMMITTED --> PUBLISHING: Notificação
    PUBLISHING --> ACTIVE: Disponível
    ACTIVE --> [*]
```

## 4. Contextos de Escrita (Quando o Controller Atua?)

O Controller não grava dados de negócio (vendas/saldos). Ele grava **Metadados de Infraestrutura**. Ele atua em 3 momentos críticos:

### A. Onboarding de Infraestrutura (Stamp Registration)

Quando o **Sindri** termina de subir um novo Cluster Kubernetes (ex: `aws-sa-east-1`):

1.  Sindri avisa o Controller: _"Novo Stamp pronto com capacidade X"_.
2.  **Controller:** Verifica se o nome é único, se a região é válida.
3.  **Controller:** Grava `INSERT INTO yggdrasil.stamps`.

### B. Alocação de Shards (Tenant Placement)

Quando um novo Grande Varejista entra no sistema:

1.  Backoffice pede: _"Aloque o Tenant X na Europa"_.
2.  **Controller:** Consulta quais Stamps da Europa têm espaço livre.
3.  **Controller:** Decide: _"Vai para o Stamp EU-Frankfurt-01"_.
4.  **Controller:** Grava `INSERT INTO yggdrasil.shards`.

### C. Failover & Draining (Rebalanceamento)

Quando um Stamp precisa ser desligado para manutenção:

1.  Operador comanda: _"Drenar Stamp Rio-01"_.
2.  **Controller:** Altera o status do Stamp para `DRAINING`.
3.  **Controller:** Atualiza o mapa para apontar os Shards afetados para o Stamp de Backup (`Failover`).
4.  **Controller:** Incrementa o `topology_epoch`, forçando todos os Sidecars a baixarem o novo mapa.

---

## 5. Fluxos e Processos

### 4.1 Workflow de Registro de Stamp

```mermaid
sequenceDiagram
    autonumber
    participant Sindri as "🔥 Sindri"
    participant Controller as "🧠 Controller"
    participant Store as "🌳 Store"

    Sindri->>Controller: RegisterStamp(Region, Cap)
    Controller->>Store: CheckConflicts(Region)
    alt Sem Conflito
        Controller->>Store: INSERT Stamp / Increment Epoch
        Store-->>Controller: OK
        Controller-->>Sindri: StampID Criado
    else Conflito
        Controller-->>Sindri: ERROR (Duplicate)
    end
```

## 5. Especificação de Interfaces

Interface interna de gestão (Admin gRPC).

- **Service:** `TopologyAdminService`
- **Métodos:**
  - `RegisterStamp(Req) returns (StampID)`
  - `DecommissionStamp(StampID)`
  - `UpdatePlacementRules(Rules)`

## 6. Persistência e Modelo de Dados

O Controller é **Stateless** em termos de armazenamento local, mas mantém cache agressivo dos metadados do _Topology Store_ para validação rápida.

## 7. Resiliência e Continuidade

- **Leader Election:** Se o líder cair, uma réplica standby assume em < 5s via `coordination.k8s.io`.
- **Atomicidade:** Todas as operações de escrita no Store são transacionais.

## 8. Observabilidade

| Métrica                     | Tipo    | Descrição                        |
| :-------------------------- | :------ | :------------------------------- |
| `topology_epoch_current`    | Gauge   | Versão atual da topologia.       |
| `controller_leader_status`  | Gauge   | 1 se for Leader, 0 se Follower.  |
| `stamp_registration_errors` | Counter | Total de rejeições por conflito. |

## 9. Dependências Explícitas

- **Topology Store:** Único ponto de persistência.
- **Kubernetes API:** Para Leader Election (Lease objects).

## 10. Governança e Operação

- **Acesso:** Restrito a serviços de Control Plane (Sindri, Vanir, Ops CLI).
- **Regras de Conflito:**
  1.  **Exclusividade de Shard Range:** `(NewStart >= ExistingStart AND NewStart < ExistingEnd)` deve ser Falso.
  2.  **Imutabilidade:** Stamps decomissionados não podem ser reusados.
