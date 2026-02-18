# Regra 05 — Arquitetura (Celular & Hexagonal)

## 1. Arquitetura Celular (Macro)

O Bifrost segue o padrão de **Cellular Architecture** para garantir isolamento e escalabilidade infinita.

- **Cell (Célula):** Unidade lógica autocontida. Processa um ou mais Tenants. Tem seu próprio banco de dados lógico (schema).
- **Stamp (Selo):** Unidade física (Cluster K8s + Yugabyte Node). Hospeda múltiplas Cells.
- **Region:** Fronteira geográfica.

### Implicações no Código

- Serviços não compartilham banco de dados com outros serviços.
- Comunicação entre domínios (ex: Huginn -> Forseti) é sempre via **gRPC** (síncrono) ou **RabbitMQ** (assíncrono).
- Todo request carrega um `Tenant-ID` que determina o roteamento.

## 2. Arquitetura Hexagonal (Micro) - Serviços Java

Cada microsserviço Java segue a **Arquitetura Hexagonal** (Ports & Adapters).

```
┌─────────────────────────────────────────────────────┐
│                    ADAPTERS (Inbound)                │
│  ┌──────────────┐  ┌──────────────────────────────┐ │
│  │ gRPC Server  │  │ REST API (JAX-RS)            │ │
│  └──────┬───────┘  └──────────┬───────────────────┘ │
│         │                     │                      │
│  ═══════╪═════════════════════╪══════════════════    │
│         │     PORTS (Inbound)  │                     │
│  ┌──────▼───────┐  ┌─────────▼──────────────────┐  │
│  │ CommandPort  │  │ QueryPort                   │  │
│  └──────┬───────┘  └─────────┬──────────────────┘  │
│         │                     │                      │
│  ┌──────▼─────────────────────▼──────────────────┐  │
│  │              DOMAIN (Core)                     │  │
│  │      Regras de Negócio Puras (Java 21)         │  │
│  └──────┬─────────────────────┬──────────────────┘  │
│         │     PORTS (Outbound) │                     │
│  ┌──────▼───────┐  ┌─────────▼──────────────────┐  │
│  │ Repository   │  │ EventPublisher              │  │
│  │ Port         │  │ Port                        │  │
│  └──────┬───────┘  └─────────┬──────────────────┘  │
│         │                     │                      │
│  ═══════╪═════════════════════╪══════════════════    │
│         │    ADAPTERS (Outbound)│                    │
│  ┌──────▼───────┐  ┌─────────▼──────────────────┐  │
│  │ YugabyteDB   │  │ RabbitMQ                    │  │
│  │ (Panache)    │  │ (SmallRye)                  │  │
│  └──────────────┘  └───────────────────────────┘   │
└─────────────────────────────────────────────────────┘
```

## Estrutura de Packages (Java)

```
com.bifrost.<module>/
├── domain/                    # 🔴 CORE — Zero dependências de framework/infra
│   ├── model/                 # Records e Entidades de Domínio
│   ├── service/               # Lógica de Negócio (Domain Services)
│   └── port/                  # Interfaces (Ports)
│       ├── inbound/           # Ports de entrada (Use Cases)
│       └── outbound/          # Ports de saída (Repos, Clients)
│
├── adapter/                   # 🔵 ADAPTERS — Infraestrutura
│   ├── inbound/
│   │   ├── grpc/              # gRPC Controllers
│   │   ├── rest/              # REST Resources
│   │   └── consumer/          # RabbitMQ Consumers
│   └── outbound/
│       ├── persistence/       # Repositories (Panache/JPA)
│       ├── producer/          # RabbitMQ Producers
│       └── client/            # gRPC Clients (External calls)
│
├── application/               # 🟢 APPLICATION — Orquestração (opcional)
│   └── usecase/               # Implementação dos Inbound Ports
│
└── config/                    # ⚙️ CONFIG — Configuração Quarkus
```

### Regra de Ouro (Java)

- **domain/** NÃO importa NADA de `adapter/`, `jakarta.*`, `io.quarkus.*`.
- **domain/** usa apenas JDK 21 e bibliotecas puras (ex: `b8583`).

## 3. Arquitetura de Operadores (Micro) - Go

Operadores K8s (Sindri/Brokkr) seguem o padrão Kubebuilder.

```
cmd/
  main.go                      # Entrypoint
api/
  v1alpha1/                    # CRD Definitions (Structs)
internal/
  controller/                  # Reconcile Logic
  usecase/                     # Lógica de négocio do Operador (se complexo)
```
