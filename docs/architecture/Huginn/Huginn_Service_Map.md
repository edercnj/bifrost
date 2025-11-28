# 🐦 Huginn — Mapa de Serviços, Operadores e Componentes

## 1. Visão Geral

O **Huginn** é o orquestrador de pagamentos da plataforma. Ele é desenhado para ser **Stateless** e **Zero-Latency**, delegando toda a persistência para o Sidecar (Yggdrasil) e isolando integrações instáveis (Adquirentes) em processos dedicados (Bulkheads).

Este mapa detalha os artefatos técnicos que compõem a camada de computação de pagamentos.

---

## 2. Serviços e Sidecars a serem criados

| Nome Técnico Sugerido          | Tipo                      | Stack              | Responsabilidade                                                                                                                                       | Origem                                | Observações                                                                                |
| :----------------------------- | :------------------------ | :----------------- | :----------------------------------------------------------------------------------------------------------------------------------------------------- | :------------------------------------ | :----------------------------------------------------------------------------------------- |
| `huginn-core`                  | **Service** (StatefulSet) | Go 1.21+ / gRPC    | Orquestrador de regras de negócio. Valida transações, calcula taxas e decide roteamento. Stateless (mas roda em StatefulSet por causa do Sidecar/SiP). | `Huginn.md` (3.2), `ADR-01`, `ADR-02` | Expõe gRPC interno e HTTP (Health). Comunica-se com Sidecar via `localhost`.               |
| `connector-iso8583-<acquirer>` | **Service** (Deployment)  | Go 1.21+ / ISO8583 | Gateway específico para cada adquirente (ex: `connector-cielo`, `connector-rede`). Mantém túneis TCP persistentes. Gerencia "Ghost Transactions".      | `ADR-02`, `ADR-06`, `ADR-09`          | **Bulkhead:** Um Deployment separado para cada parceiro. Escala independentemente do Core. |
| `yggdrasil-sidecar`            | **Sidecar** (Container)   | Go 1.21+           | _Ver mapa do Yggdrasil._ Injetado no Pod do `huginn-core`.                                                                                             | `ADR-01`                              | Dependência crítica de infraestrutura.                                                     |

---

## 3. Operadores, CRDs e Infra Declarativa

| Nome do Operador  | CRDs Gerenciados      | Escopo   | Origem      | Descrição                                                                                                                       |
| :---------------- | :-------------------- | :------- | :---------- | :------------------------------------------------------------------------------------------------------------------------------ |
| `brokkr-operator` | `UnifiedBusinessCell` | Regional | `Brokkr.md` | O Huginn é deployado como parte de uma Célula (UBC) gerenciada pelo Brokkr. O Brokkr injeta as configurações de rotas e chaves. |

---

## 4. Databases, Schemas e Storage

| Nome Lógico      | Tipo       | Engine          | Papel                                                                                                                            | Origem   | Estratégia de Replicação                |
| :--------------- | :--------- | :-------------- | :------------------------------------------------------------------------------------------------------------------------------- | :------- | :-------------------------------------- |
| `sip-buffer-pvc` | **Volume** | PVC (Local SSD) | **Resiliência:** Buffer de escrita para modo Offline. Montado no container do Sidecar, mas vital para a sobrevivência do Huginn. | `ADR-08` | Local ao Pod. Criptografado em repouso. |

---

## 5. Tópicos, Filas e Event Streams

| Tópico / Subject | Tipo       | Sistema         | Produtores          | Consumidores                       | Origem   |
| :--------------- | :--------- | :-------------- | :------------------ | :--------------------------------- | :------- |
| `payment.events` | **Stream** | Yugabyte CDC    | `yggdrasil-sidecar` | `connector-*` (para Late Reversal) | `ADR-06` |
| `ghost.reversed` | **Event**  | RabbitMQ 3.13.x | `connector-*`       | Backoffice / Audit                 | `ADR-06` |

---

## 6. SDKs e Bibliotecas Internas

| Nome da Lib             | Linguagem | Propósito                                                                                             | Origem            |
| :---------------------- | :-------- | :---------------------------------------------------------------------------------------------------- | :---------------- |
| `bifrost-iso8583-lib`   | Go        | Parser/Packer de mensagens ISO 8583 otimizado e compatível com dialetos de adquirentes locais.        | `ADR-02`          |
| `huginn-grpc-contracts` | Protobuf  | Definições de serviço `Authorize`, `Capture`, `Cancel` usadas pelo Muninn (via Gateway) e Conectores. | `Huginn.md` (8.1) |

---

## 7. Diagramas Necessários

### Diagrama de Pod (Sidecar + PVC)

```mermaid
flowchart LR
    subgraph Pod["Pod: huginn-core"]
        App["huginn-core"]
        Sidecar["yggdrasil-sidecar"]
        PVC["sip-buffer-pvc"]
    end

    App -- "gRPC localhost" --> Sidecar
    Sidecar -- "IO SiP" --> PVC
```

### Diagrama de Sequência: Ghost Transaction / Blind Reversal

```mermaid
sequenceDiagram
    autonumber
    participant SDK as "SDK"
    participant UBC1 as "UBC-Home"
    participant UBC2 as "UBC-Spare"
    participant Conn as "Connector ISO8583"
    participant Acq as "Adquirente"

    SDK->>UBC1: POST /authorize
    UBC1--xSDK: 500 (crash)
    SDK->>UBC2: POST /reverse (x-failover-origin=UBC1)
    UBC2->>Conn: Send reversal (Blind)
    Conn->>Acq: 0400
    Acq-->>Conn: 0410
    Conn-->>UBC2: Reversal OK
    UBC2-->>SDK: 200 OK
```

---

## 8. Alterações necessárias no arquivo de arquitetura

- [ ] **Explicitar a lista de Conectores:** Listar quais adquirentes iniciais serão suportados (Cielo, Rede, Getnet, etc.) para dimensionar os Deployments.
- [ ] **Detalhar a Lib ISO8583:** Mencionar se será usada uma lib open-source ou proprietária.
- [ ] **Refinar Seção de Dependências:** Adicionar o `brokkr-operator` como dependência de deployment.
