# Regra 05 — Arquitetura Hexagonal (Ports & Adapters)

## Visão Geral
O authorizer-simulator segue a **Arquitetura Hexagonal** (Ports & Adapters), separando claramente o domínio de negócio da infraestrutura.

```
┌─────────────────────────────────────────────────────┐
│                    ADAPTERS (Inbound)                │
│  ┌──────────────┐  ┌──────────────────────────────┐ │
│  │ TCP Socket   │  │ REST API (JAX-RS)            │ │
│  │ (ISO 8583)   │  │ /api/v1/merchants            │ │
│  └──────┬───────┘  └──────────┬───────────────────┘ │
│         │                     │                      │
│  ═══════╪═════════════════════╪══════════════════    │
│         │     PORTS (Inbound)  │                     │
│  ┌──────▼───────┐  ┌─────────▼──────────────────┐  │
│  │ MessagePort  │  │ MerchantManagementPort      │  │
│  └──────┬───────┘  └─────────┬──────────────────┘  │
│         │                     │                      │
│  ┌──────▼─────────────────────▼──────────────────┐  │
│  │              DOMAIN (Core)                     │  │
│  │  ┌─────────────────┐  ┌───────────────────┐   │  │
│  │  │ Authorization    │  │ Transaction       │   │  │
│  │  │ Engine           │  │ Domain Model      │   │  │
│  │  └─────────────────┘  └───────────────────┘   │  │
│  │  ┌─────────────────┐  ┌───────────────────┐   │  │
│  │  │ Message Router   │  │ Decision Rules    │   │  │
│  │  └─────────────────┘  └───────────────────┘   │  │
│  └──────┬─────────────────────┬──────────────────┘  │
│         │     PORTS (Outbound) │                     │
│  ┌──────▼───────┐  ┌─────────▼──────────────────┐  │
│  │ Persistence  │  │ TransactionLogPort          │  │
│  │ Port         │  │                              │  │
│  └──────┬───────┘  └─────────┬──────────────────┘  │
│         │                     │                      │
│  ═══════╪═════════════════════╪══════════════════    │
│         │    ADAPTERS (Outbound)│                    │
│  ┌──────▼───────┐  ┌─────────▼──────────────────┐  │
│  │ PostgreSQL   │  │ Transaction Logger          │  │
│  │ (Panache)    │  │ (SLF4J + DB)               │  │
│  └──────────────┘  └───────────────────────────┘   │
└─────────────────────────────────────────────────────┘
```

## Estrutura de Packages
```
com.bifrost.simulator/
├── domain/                    # 🔴 CORE — Zero dependências externas
│   ├── model/                 # Entidades de domínio (Transaction, Merchant, Terminal)
│   ├── engine/                # Engine de autorização e regras de decisão
│   ├── rule/                  # Regras de negócio (CentsRule, TimeoutRule)
│   └── port/                  # Interfaces (Ports)
│       ├── inbound/           # Ports de entrada (MessagePort, MerchantPort)
│       └── outbound/          # Ports de saída (PersistencePort, LogPort)
│
├── adapter/                   # 🔵 ADAPTERS — Implementações de infraestrutura
│   ├── inbound/
│   │   ├── socket/            # TCP Socket adapter (Vert.x/Netty)
│   │   │   ├── TcpServer.java
│   │   │   ├── MessageFrameDecoder.java
│   │   │   └── IsoMessageHandler.java
│   │   └── rest/              # REST API adapter (JAX-RS)
│   │       ├── MerchantResource.java
│   │       └── TerminalResource.java
│   └── outbound/
│       ├── persistence/       # PostgreSQL adapter (Panache)
│       │   ├── entity/        # JPA Entities
│       │   ├── repository/    # Panache Repositories
│       │   └── mapper/        # Entity ↔ Domain mappers
│       └── logging/           # Logging adapter
│
├── application/               # 🟢 APPLICATION — Orquestração (Use Cases)
│   ├── AuthorizeTransactionUseCase.java
│   ├── ProcessReversalUseCase.java
│   ├── ManageMerchantUseCase.java
│   └── EchoTestUseCase.java
│
└── config/                    # ⚙️ CONFIG — Configuração Quarkus
    ├── SimulatorConfig.java
    └── ApplicationLifecycle.java
```

## Regras de Dependência (RÍGIDAS)
```
adapter.inbound → application → domain ← adapter.outbound
                                  ↑
                           (ports/interfaces)
```

### Regra de Ouro
- **domain/** NÃO importa NADA de `adapter/`, `jakarta.*`, `io.quarkus.*`
- **domain/** usa apenas JDK 21 + b8583 library
- **application/** orquestra domain e ports, NÃO conhece implementações de adapter
- **adapter/** implementa ports e faz conversão entre formatos externos e domínio

### Dependências Permitidas
| Package | Pode depender de |
|---------|-----------------|
| domain.model | JDK 21, b8583 |
| domain.engine | domain.model, domain.rule, domain.port |
| domain.port | domain.model |
| application | domain.* |
| adapter.inbound.socket | application, domain.port, Vert.x/Netty, b8583 |
| adapter.inbound.rest | application, domain.port, JAX-RS, Jackson |
| adapter.outbound.persistence | domain.port, domain.model, JPA, Panache |
| config | Quarkus Config, CDI |

## Thread-Safety
| Classificação | Classes | Regra |
|--------------|---------|-------|
| Stateless (CDI Singleton) | Services, Repositories, Handlers | `@ApplicationScoped`, sem estado mutável |
| Request-Scoped | REST Resources | `@RequestScoped` se necessário |
| Imutável | Records (DTOs, VOs) | Thread-safe por design |
| Managed | JPA Entities | Apenas dentro de transação, nunca compartilhar entre threads |

## Persistência
- **JPA Entities** vivem em `adapter.outbound.persistence.entity`
- **Domain Models** vivem em `domain.model` — são Records ou classes imutáveis
- **Mappers** convertem Entity ↔ Domain — vivem em `adapter.outbound.persistence.mapper`
- NUNCA expor JPA Entities fora do adapter de persistência
