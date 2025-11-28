# ADR-BIFROST-17: Adoção de Go como Linguagem Padrão

**Status:** Accepted
**Data:** 2025-11-28
**Decisores:** Bifrost Platform Team
**Impacto:** Todos os microserviços de backend (Huginn, Heimdall, Sindri, etc.)

## Contexto

O Bifrost requer uma linguagem de programação que ofereça alta performance, baixo footprint de memória e suporte nativo a concorrência para lidar com milhares de Sidecars e Gateways distribuídos. As alternativas consideradas foram Java (Spring Boot), Node.js e Rust.

## Decisão

Adotaremos **Go (Golang) versão 1.22+** como a linguagem padrão para o desenvolvimento de todos os componentes de backend do Control Plane e Data Plane.

## Justificativa

1.  **Concorrência:** O modelo de Goroutines permite lidar com milhares de conexões simultâneas com overhead mínimo, ideal para o padrão Sidecar.
2.  **Performance:** Compilação para binário nativo sem dependência de VM (JVM), resultando em cold starts rápidos e menor consumo de RAM.
3.  **Simplicidade:** A linguagem é opinativa e simples, facilitando a manutenção e o onboarding de novos engenheiros.
4.  **Ecossistema:** Forte suporte para ferramentas Cloud-Native (Kubernetes, Prometheus, gRPC, NATS) que já são escritas em Go.

## Consequências

**Positivas:**

- Redução de custos de infraestrutura (menor CPU/RAM).
- Builds e deploys mais rápidos.
- Consistência na stack tecnológica.

**Negativas:**

- Curva de aprendizado para desenvolvedores vindos de Java/Node.js.
- Gerenciamento de dependências (Go Modules) requer disciplina.

## Conformidade

- Todos os novos serviços devem ser inicializados usando o template Go do Bifrost.
- O CI/CD deve validar a versão do Go (1.22+) e rodar linters padrão (`golangci-lint`).

## Referências

- [Go 1.22 Release Notes](https://go.dev/doc/go1.22)
- [ADR-BIFROST-13: Abordagem Contract-First](./ADR-BIFROST-13.md)
