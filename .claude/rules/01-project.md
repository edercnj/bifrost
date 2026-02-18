# Regra 01 — Identidade e Restrições do Projeto

## Identidade
- **Nome:** authorizer-simulator
- **Tipo:** Aplicação servidora (não é biblioteca)
- **Propósito:** Simulador de autorizador de transações financeiras ISO 8583 (1987, 1993, 2021)
- **Framework:** Java 21 + Quarkus
- **Banco de Dados:** PostgreSQL (containerizado no Kubernetes)
- **Protocolo:** TCP Socket (ISO 8583) + REST API (gerenciamento)
- **Deploy:** Kubernetes (cloud-agnostic)
- **Dependência ISO:** com.bifrost:b8583 (biblioteca de parsing/packing ISO 8583)

## Fonte de Verdade (Hierarquia)
1. EPIC-001 (visão e regras globais)
2. ADRs (decisões arquiteturais)
3. STORY-NNN (requisitos detalhados)
4. Rules (.claude/rules/)
5. Código-fonte

## Idioma
- Código Java: **inglês** (classes, métodos, variáveis, Javadoc)
- Commits: **inglês** (Conventional Commits)
- Stories e documentação de negócio: **português**
- ADRs: **português**
- Logs da aplicação: **inglês**

## Coordenadas Maven
```xml
<groupId>com.bifrost</groupId>
<artifactId>authorizer-simulator</artifactId>
<version>0.1.0-SNAPSHOT</version>
<packaging>jar</packaging>
```

## Stack Tecnológico
| Camada | Tecnologia |
|--------|-----------|
| Framework | Quarkus 3.x (latest stable) |
| Linguagem | Java 21 (LTS) |
| Build | Maven 3.9+ |
| Banco de Dados | PostgreSQL 16+ |
| ORM | Hibernate ORM with Panache |
| Migração DB | Flyway |
| Socket TCP | Vert.x / Netty (via Quarkus) |
| REST API | RESTEasy Reactive (JAX-RS) |
| JSON | Jackson |
| Health/Metrics | OpenTelemetry (Traces, Metrics, Logs) + SmallRye Health |
| Build Nativo | Quarkus Native (GraalVM / Mandrel) |
| Container | Docker / Podman |
| Orquestração | Kubernetes (qualquer distribuição) |
| Testes | JUnit 5 + AssertJ + Testcontainers + REST Assured |
| ISO 8583 | com.bifrost:b8583 |

## Restrições
- **Cloud-Agnostic:** NENHUMA dependência de serviços específicos de cloud (AWS, GCP, Azure)
- **PostgreSQL no K8S:** O banco de dados roda como StatefulSet no Kubernetes, não como serviço gerenciado
- **Sem vendor lock-in:** Usar apenas APIs padrão (JPA, JAX-RS, CDI) quando possível
- **Escalabilidade horizontal:** A aplicação deve ser stateless para permitir múltiplas réplicas
- **Configuração externalizada:** Todas as configurações via environment variables ou ConfigMaps
- **Quarkus Native:** Build nativo obrigatório para produção (startup < 100ms, RSS < 128MB)
- **Multi-Versão ISO:** Suporte obrigatório às 3 versões ISO 8583 (1987, 1993, 2021) via lib b8583
- **OpenTelemetry:** Observabilidade via OpenTelemetry (OTLP), sem vendor lock-in em backends de monitoramento
