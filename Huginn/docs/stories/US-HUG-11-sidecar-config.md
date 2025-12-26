# História de Usuário: Configuração de Recursos do Sidecar

**ID:** US-HUG-11
**TYPE:** Feature
**Epic:** Operations & Infrastructure
**Componente:** `yggdrasil-sidecar`

---

## Descrição

Como **Engenheiro de Performance**,
Eu quero **ajustar os limites de CPU/Memória e Buffer do Sidecar**,
Para que **ele não seja morto por OOM (Out of Memory) durante picos de SiP**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: QoS Guaranteed

**Dado** o manifesto do Pod Huginn
**Quando** configuro o container `yggdrasil-sidecar`
**Então** `requests` e `limits` devem ser iguais (ex: 500m CPU, 512Mi RAM) para garantir QoS Class `Guaranteed`

### Cenário 2: Volume de Buffer

**Dado** a necessidade de SiP
**Quando** configuro o PVC
**Então** ele deve ter tamanho suficiente (ex: 10GB) e IOPS garantido para aguentar a escrita sequencial

### Cenário: Observabilidade

**Dado** que o sidecar inicia
**Então** logs de configuração (limit/request) devem ser emitidos
**E** métricas de uso de recursos (CPU/Memória) do sidecar devem ser coletadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **K8s:** Resource Requirements.
2.  **Storage:** StorageClass GP3/IO1.

---

## Dependências

- Cluster K8s.

## Referências

- [ADR-HUGINN-01] Stateless Core (Sidecar Pattern)
