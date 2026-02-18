# Regra 01 — Identidade e Restrições do Projeto

## Identidade

- **Nome:** Bifrost Platform
- **Tipo:** Plataforma de Payments-as-Infrastructure
- **Propósito:** Processamento de pagamentos, liquidação e orquestração de infraestrutura multicloud.
- **Arquitetura:** Celular (Macro) + Hexagonal (Micro)

## Stack Tecnológico Principal

### Business Services (Huginn, Muninn, Forseti, etc.)

| Camada             | Tecnologia                                           |
| ------------------ | ---------------------------------------------------- |
| **Linguagem**      | **Java 21 (LTS)**                                    |
| **Framework**      | **Quarkus 3.x** (latest stable)                      |
| **Build**          | Maven 3.9+                                           |
| **Banco de Dados** | YugabyteDB (via PostgreSQL driver)                   |
| **ORM**            | Hibernate ORM with Panache                           |
| **Comunicação**    | gRPC (Interno) / REST (Externo) / RabbitMQ (Eventos) |
| **Build Nativo**   | Quarkus Native (GraalVM / Mandrel)                   |

### Kubernetes Operators (Sindri, Brokkr)

| Camada        | Tecnologia                                      |
| ------------- | ----------------------------------------------- |
| **Linguagem** | **Go 1.22+**                                    |
| **Framework** | Operator SDK / Kubebuilder / Controller Runtime |
| **Build**     | Make / Go Modules                               |

## Fonte de Verdade (Hierarquia)

1. EPIC-001 (visão e regras globais)
2. ADRs (decisões arquiteturais em `docs/adrs/`)
3. STORY-NNN (requisitos detalhados em `stories/`)
4. Rules (.claude/rules/)
5. Código-fonte

## Idioma

- Código (Java/Go): **inglês** (classes, métodos, variáveis, Javadoc/GoDoc)
- Commits: **inglês** (Conventional Commits)
- Stories e documentação de negócio: **português**
- ADRs: **português**
- Logs da aplicação: **inglês**

## Coordenadas Maven (Java)

```xml
<groupId>com.bifrost</groupId>
<artifactId>[module-name]</artifactId>
<version>0.1.0-SNAPSHOT</version>
```

## Restrições Gerais

- **Cloud-Agnostic:** NENHUMA dependência de serviços específicos de cloud (AWS, GCP, Azure) no código de domínio.
- **Sem vendor lock-in:** Usar padrões abertos (OpenTelemetry, CloudEvents, JDBC).
- **Configuração externalizada:** Todas as configurações via environment variables, ConfigMaps ou Secrets.

## Restrições Java/Quarkus

- **Quarkus Native:** Build nativo obrigatório para produção (startup < 100ms, RSS < 128MB).
- **Sem Reflection:** Evitar reflection em tempo de execução para compatibilidade nativa.
- **Blocking vs Non-Blocking:** Usar `Multi`/`Uni` (Mutiny) para I/O, `Virtual Threads` (`@RunOnVirtualThread`) para bloqueante.

## Restrições Go (Operators)

- **Kubernetes Native:** Usar `client-go` e `controller-runtime`.
- **Distroless:** Imagens base devem ser `gcr.io/distroless/static:nonroot`.
