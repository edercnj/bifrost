# Yggdrasil Controller (The Brain)

**Nome Técnico:** `yggdrasil-controller`
**Tipo:** Control Plane Orchestrator / Block Producer
**Tech Stack:** Java 21 / Quarkus, Leader Election (K8s), gRPC, **Svalinn Client (Signing)**

## 1. Visão Geral

O **Yggdrasil Controller** evoluiu de um simples orquestrador para um **Block Producer**. Ele é responsável por agrupar transações de topologia em **Blocos Imutáveis**, calcular a Raiz de Merkle e assinar digitalmente o novo estado do mundo.

**Objetivo:** Garantir que nenhuma alteração na topologia (ex: criação de Stamp) ocorra sem consenso, auditoria e finalização criptográfica.

## 2. Responsabilidades

1. **Block Production:** Coletar transações pendentes (Mempool), ordenar e criar um novo Bloco.
2. **Finality Gadget:** Assinar o bloco via **Svalinn** e comitá-lo no **Ledger (immuDB)**.
3. **Conflict Resolution:** Garantir unicidade de Shards e Stamps antes da inclusão no bloco.
4. **Validation:** Verificar integridade estrutural e criptográfica do estado anterior (PreviousHash).

### 2.1 Distinção Arquitetural (Filosofia)

Para evitar confusão com outros componentes, adotamos a divisão **Legislativo vs Executivo**:

| Componente     | Papel                       | Analogia   | Responsabilidade                                                                                 |
| :------------- | :-------------------------- | :--------- | :----------------------------------------------------------------------------------------------- |
| **Controller** | **Block Producer** (Miner)  | _Cartório_ | Registra, carimba e arquiva a "mudança de lei". Garante a cadeia de custódia (Chain of Custody). |
| **Sidecar**    | **Light Client** (Verifier) | _Fiscal_   | Verifica a assinatura do cartório antes de aceitar a "lei". Não confia, valida.                  |

> **Em resumo:** O Controller **produz blocos assinados**. O Sidecar **consome e valida blocos**.

## 3. Arquitetura Interna

O Controller utiliza o padrão de **Leader Election** do Kubernetes para garantir que apenas uma instância ativa processe escritas por vez (Active-Passive).

### 3.1 Ciclo de Produção de Bloco

Cada mudança na topologia gera um novo **Block Height** (substituindo o antigo "Epoch").

```mermaid
stateDiagram-v2
    [*] --> MEMPOOL: Transação Recebida
    MEMPOOL --> PROPOSING: Ordenação
    PROPOSING --> SIGNING: Hash & Assinatura (Svalinn)
    SIGNING --> COMMITTING: Escrita no immuDB
    COMMITTING --> BROADCAST: Notificação (Streamer)
    BROADCAST --> [*]

    SIGNING --> REJECTED: Falha de Assinatura
    COMMITTING --> REJECTED: Conflito no Ledger
```

## 4. Contextos de Escrita (Quando o Controller Atua?)

O Controller não grava dados de negócio (vendas/saldos). Ele grava **Metadados de Infraestrutura**. Ele atua em 3 momentos críticos:

### A. Onboarding de Infraestrutura (Stamp Registration)

Quando o **Sindri** termina de subir um novo Cluster Kubernetes (ex: `aws-sa-east-1`):

1. **Sindri:** avisa o Controller: _"Novo Stamp pronto com capacidade X"_.
2. **Controller:** verifica se o nome é único, se a região é válida.
3. **Controller:** grava `INSERT INTO yggdrasil.stamps`.

### B. Alocação de Shards (Tenant Placement)

Quando um novo Grande Varejista entra no sistema:

1. **Backoffice:** pede: _"Aloque o Tenant X na Europa"_.
2. **Controller:** consulta quais Stamps da Europa têm espaço livre.
3. **Controller:** decide: _"Vai para o Stamp EU-Frankfurt-01"_.
4. **Controller:** grava `INSERT INTO yggdrasil.shards`.

### C. Failover & Draining (Rebalanceamento)

Quando um Stamp precisa ser desligado para manutenção:

1. **Operador:** comanda: _"Drenar Stamp Rio-01"_.
2. **Controller:** Gera Tx `UPDATE Status=DRAINING`.
3. **Controller:** Atualiza mapa de shards para Failover.
4. **Controller:** Fecha Bloco `H+1`, assina e publica.
5. **Ledger:** Registra permanentemente a operação de drenagem auditável.

---

## 5. Fluxos e Processos

### 4.1 Workflow de Registro de Stamp (Consensus Flow)

```mermaid
sequenceDiagram
    autonumber
    participant Sindri as "🔥 Sindri"
    participant Controller
    participant Svalinn as "🔑 Svalinn"
    participant Ledger as "⛓️ immuDB"

    Sindri->>Controller: RegisterStamp(Region, Cap)
    Controller->>Controller: Validate & Create Tx

    Note over Controller, Svalinn: Finalization Gadget
    Controller->>Controller: Calculate Merkle Root
    Controller->>Svalinn: Sign(BlockHeader)
    Svalinn-->>Controller: Signature (ECDSA)

    Controller->>Ledger: CommitBlock(Header + Txs)
    Ledger-->>Controller: BlockHeight: 1024
    Controller-->>Sindri: Confirmed (Block 1024)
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

| Métrica                    | Tipo      | Descrição                         |
| :------------------------- | :-------- | :-------------------------------- |
| `topology_block_height`    | Gauge     | Altura atual do Ledger (Versão).  |
| `controller_leader_status` | Gauge     | 1 se for Leader, 0 se Follower.   |
| `block_signing_latency_ms` | Histogram | Tempo gasto assinando no Svalinn. |
| `ledger_commit_errors`     | Counter   | Falhas ao persistir no immuDB.    |

## 9. Dependências Explícitas

- **Legder (immuDB):** Persistência imutável.
- **Svalinn (KMS):** Para assinatura digital dos blocos da topologia.
  - **Key Management:** Cada Controller utiliza uma chave privada ECDSA (curva secp256k1) armazenada no Svalinn HSM. As chaves públicas correspondentes são distribuídas para todos os Sidecars via canal seguro durante o bootstrap.
  - **Key Rotation:** Rotação de chaves é realizada através de período de transição onde ambas as chaves (antiga e nova) são válidas. Durante o período de overlap (ex.: 24h), blocos podem ser assinados com a nova chave, mas Sidecars ainda aceitam ambas. Após o período de transição, a chave antiga é revogada.
  - **High Availability:** O Svalinn é executado em cluster com 3+ nós distribuídos em múltiplas zonas. Se o Svalinn se tornar indisponível, o Controller entra em **modo degradado**: (1) não produz novos blocos, (2) continua servindo o último estado assinado via cache, (3) dispara alertas críticos para operação. O sistema tolera indisponibilidade do Svalinn por até o TTL do último checkpoint (tipicamente 5-10 minutos) antes que Sidecars comecem a rejeitar operações.
- **Kubernetes API:** Para Leader Election.

## 10. Governança e Operação

- **Acesso:** Restrito a serviços de Control Plane (Sindri, Vanir, Ops CLI).
- **Regras de Conflito:**
  1. **Exclusividade de Shard Range:** `(NewStart >= ExistingStart AND NewStart < ExistingEnd)` deve ser Falso.
  2. **Imutabilidade:** Stamps decomissionados não podem ser reusados.
