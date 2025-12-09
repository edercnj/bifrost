# Yggdrasil Controller (The Brain)

**Nome Técnico:** `yggdrasil-controller`
**Tipo:** Control Plane Orchestrator
**Tech Stack:** Go 1.22, Leader Election (K8s), gRPC

## 1. Visão Geral

O **Yggdrasil Controller** é o orquestrador que governa a escrita na topologia. Diferente da _API_ (que é leitura), o Controller é o único componente autorizado a alterar o estado do mundo (criar Stamps, mover Tenants, alterar Shards), garantindo consistência sequencial.

## 2. Responsabilidades

1.  **Epoch Authority:** Gerar e validar versões da topologia (`topology_epoch`).
2.  **Conflict Resolution:** Impedir overlapping de Shards ou duplicidade de nomes de Stamps.
3.  **Validation:** Garantir que novos Stamps provisionados pelo Sindri atendam aos requisitos antes de entrarem no catálogo.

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

## 4. Fluxos e Processos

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
