# ADR-BIF-008: Java 21 + Quarkus como linguagem principal e Go para Operadores

**Status:** Accepted
**Data:** 2026-02-17
**Autor:** Antigravity (Architect Agent)
**Deciders:** CTO, Platform Engineering Team

## Contexto

O Bifrost é uma plataforma crítica para transações financeiras. A escolha da stack tecnológica impacta diretamente a produtividade, performance e manutenibilidade. Precisamos equilibrar a expertise do time, ecossistema disponível e adequação à tarefa.

Cenário:

1.  **Core Business:** Regras de negócio complexas, integrações, processamento de ISO 8583.
2.  **Infraestrutura:** Orquestração de Kubernetes, CRDs, automação de nuvem.

## Decisão

1.  **Java 21 + Quarkus:** Adotado como padrão para **TODOS os Serviços de Negócio e APIs** (Huginn, Muninn, Forseti, etc.).
    - **Motivo:** Ecossistema Java maduro, tipagem forte, excelente performance com Quarkus (Native ou JVM), e alinhamento com a expertise do mercado enterprise financeiro. Reactive Messaging e integração com GraalVM são diferenciais.
2.  **Go (Golang):** Adotado **EXCLUSIVAMENTE para Operadores Kubernetes** (`Sindri Controller` e `Brokkr Operator`).
    - **Motivo:** Go é a linguagem nativa do Kubernetes. Bibliotecas como `controller-runtime` e `client-go` são o padrão da indústria para escrever controladores e CRDs. A performance e footprint são ideais para processos de infraestrutura que rodam como sidecars ou daemons.

## Consequências

### Positivas

- **Produtividade de Negócio:** Desenvolvedores focam em regras de negócio com ferramentas robustas (Java).
- **Eficiência de Infra:** Operadores leves e rápidos em Go, integrando nativamente com K8s API.
- **Separação de Concerns:** Clara distinção entre "código de aplicação" (Java) e "código de plataforma/infra" (Go).

### Negativas

- **Context Switching:** Times Full-cycle podem precisar conhecer duas linguagens (Java e Go) se mantiverem tanto o app quanto o operador.
- **Tooling Duplicado:** Necessidade de pipelines de CI/CD para Maven (Java) e Make/Go Modules (Go).

### Riscos

- **Fragmentação de Conhecimento:** Risco de criar silos de "Devs Java" vs "Devs Go". (Mitigação: Skill sharing, abstrações claras via CRDs).

## Alternativas Consideradas

### Alternativa 1: Tudo em Java (Quarkus Operator SDK)

- **Prós:** Stack única.
- **Contras:** O SDK Java para K8s ainda corre atrás do Go em termos de features e comunidade. Cold start de operadores Java (mesmo nativos) pode ser complexo de tunar em comparação ao Go estático.

### Alternativa 2: Tudo em Go

- **Prós:** Performance, consistência.
- **Contras:** Perda do ecossistema Java (bibliotecas financeiras, maturidade de frameworks web/ORM como Hibernate/Panache). Curva de aprendizado alta para devs Java experientes em regras de negócio complexas.

## Referências

- Bifrost/docs/ARCHITECTURE-OVERVIEW.md
- quarkus.io
- kubernetes.io/docs/concepts/extend-kubernetes/operator/
