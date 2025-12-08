# História de Usuário: RabbitMQ Setup

**ID:** US-BIF-05
**TYPE:** Feature
**Epic:** Data Plane Infrastructure
**Componente:** `Infrastructure (Helm/Operator)`

---

## Descrição

Como **Desenvolvedor Backend**,
Eu quero **um cluster RabbitMQ para troca de mensagens assíncronas**,
Para que **eu possa desacoplar os serviços e implementar Event Sourcing**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Cluster HA

**Dado** que instalo o RabbitMQ Cluster Operator
**Quando** defino um cluster com 3 réplicas
**Então** as filas devem ser espelhadas (Quorum Queues) entre os nós
**E** o serviço deve sobreviver à queda de 1 nó

### Cenário 2: Plugins e Auth

**Dado** o cluster rodando
**Quando** acesso o Management UI
**Então** devo conseguir logar com credenciais geradas pelo Vault
**E** o plugin `rabbitmq_prometheus` deve estar habilitado

### Cenário: Observabilidade

**Dado** que o cluster RabbitMQ está operando
**Então** métricas de filas (tamanho, consumidores) devem ser exportadas
**E** logs de conexão e erros devem ser centralizados

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Tipo de Fila:** Quorum Queues (para consistência de dados).
2.  **Persistência:** PVCs dedicados para cada nó.
3.  **Observabilidade:** Sidecar ou plugin para exportar métricas.

---

## Dependências

- Cluster K8s.

## Referências

- [Bifrost.md] Seção 2 - Stack Tecnológico (RabbitMQ)
