# História de Usuário: Provisionamento de K8s Clusters (Stamps)

**ID:** US-BIF-02
**TYPE:** Feature
**Epic:** Foundation & Networking
**Componente:** `Infrastructure (Terraform/Sindri)`

---

## Descrição

Como **Sindri Operator**,
Eu quero **provisionar clusters Kubernetes padronizados (Stamps)**,
Para que **eu possa escalar a capacidade física da plataforma horizontalmente**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Criação de Stamp

**Dado** uma definição de Stamp (Região, Tamanho, Versão K8s)
**Quando** aplico a configuração
**Então** um cluster Kubernetes deve ser criado na VPC correta
**E** os Node Groups devem estar distribuídos em múltiplas AZs (Alta Disponibilidade)

### Cenário 2: Configuração Base

**Dado** que o cluster está `Ready`
**Quando** verifico os addons
**Então** CNI (VPC CNI), CSI (EBS/Storage) e CoreDNS devem estar operacionais

---

## Requisitos Técnicos

1.  **Versão:** Kubernetes 1.29.x.
2.  **Nodes:** Spot Instances para stateless, On-Demand para stateful (DB).
3.  **ADR Compliance:** Seguir `ADR-BIFROST-07` (Everything on Kubernetes).

---

## Dependências

- VPC criada (US-BIF-01).

## Referências

- [ADR-BIFROST-07] Everything on Kubernetes
