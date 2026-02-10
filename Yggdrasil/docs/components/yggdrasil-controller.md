---
id: yggdrasil-controller
title: Yggdrasil Controller (Consensus Orchestrator)
type: Component-Architecture
version: 3.0.0
compatibility: ["yggdrasil-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "Kubernetes Operator SDK"]
domain: Control-Plane
owners: ["Bifrost Data Platform Team"]
status: Final
---

# Yggdrasil Controller (Consensus Orchestrator)

**Yggdrasil Controller** é o "Cérebro" do Consenso Global. Ele não move dados
(isso é o Streamer), ele **move estados**. Ele é responsável por registrar
Stamps, orquestrar a eleição de líderes de shards e comitar os headers de blocos
no Global Ledger.

## 1. Responsabilidades

1. **Stamp Registration (Onboarding):**
    - Recebe solicitações do **Sindri** para registrar novos Stamps.
    - Aloca IDs de Stamp únicos e faixas de Shard (VNodes).
2. **Topology Updates:**
    - Quando um novo Stamp entra online, o Controller atualiza o Mapa Global de
      Topologia.
    - Propaga a nova epoch de topologia para o **Topology Service**.
3. **Global Ledger Commit:**
    - Recebe os Block Headers dos Sidecars (via Streamer ou direto).
    - Ordena e insere os headers no **immuDB** (Global Ledger), garantindo uma
      timeline linear e imutável.

## 2. Arquitetura

```mermaid
graph TD
    subgraph Yggdrasil_Controller ["Yggdrasil Controller"]
        RegMgr[Registration Manager]
        TopoOrch[Topology Orchestrator]
        LedgerWriter[Ledger Writer]

        RegMgr -- "New Stamp?" --> TopoOrch
        TopoOrch -- "Update Map" --> DB[(YugabyteDB World State)]
        LedgerWriter -- "Commit Header" --> ImmuDB[(immuDB Ledger)]
    end

    Sindri -- "RegisterStamp()" --> RegMgr
    Sidecar -- "PublishHeader()" --> LedgerWriter
```

## 3. Fluxos Críticos

### 3.1 Registro de Stamp

1. **Sindri** provisiona recursos físicos (K8s) e chama
   `Controller.RegisterStamp(Region, Config)`.
2. **Controller** valida a requisição e gera um `StampID`.
3. **Controller** calcula os VNodes (Shards) para o novo Stamp.
4. **Controller** atualiza o `global_topology_map` no YugabyteDB.
5. **Controller** incrementa o `TopologyEpoch`.

### 3.2 Commit de Bloco (Consenso)

1. **Sidecar** sela um bloco e envia o Header assinado.
2. **Controller** verifica a assinatura do Sidecar (usando chave pública do
   Svalinn).
3. **Sidecar** sela um bloco e envia o Header assinado.
4. **Controller** verifica a assinatura do Sidecar (usando chave pública do
   Svalinn).
5. **Controller** verifica se o `PreviousHash` bate com o último head conhecido
   para aquele Stamp.
6. **Controller** escreve no immuDB.
7. **Controller** emite Ack.

## 4. Configuração

| Variável                | Tipo     | Descrição                                |
| :---------------------- | :------- | :--------------------------------------- |
| `LEDGER_GRPC_URL`       | Host     | Endpoint do immuDB                       |
| `WORLD_STATE_JDBC`      | JDBC     | Conexão YugabyteDB                       |
| `TOPOLOGY_REFRESH_RATE` | Duration | Intervalo de broadcast de nova topologia |

## 5. Observabilidade

| Métrica                         | Tipo    | Descrição                     |
| :------------------------------ | :------ | :---------------------------- |
| `ygg_controller_stamps_active`  | Gauge   | Total de Stamps gerenciados   |
| `ygg_controller_ledger_commits` | Counter | Headers comitados com sucesso |
| `ygg_controller_topology_epoch` | Gauge   | Versão atual do mapa global   |
