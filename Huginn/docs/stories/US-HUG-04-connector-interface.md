# História de Usuário: Interface gRPC com Conectores

**ID:** US-HUG-04
**TYPE:** Feature
**Epic:** Connector Integration
**Componente:** `huginn-core`

---

## Descrição

Como **Huginn Orchestrator**,
Eu quero **me comunicar com os gateways de adquirentes através de um contrato gRPC padronizado**,
Para que **eu seja agnóstico às especificidades do protocolo ISO8583 de cada parceiro**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Roteamento Dinâmico

**Dado** que o Merchant está configurado para usar "CIELO"
**Quando** preciso autorizar uma transação
**Então** devo invocar o serviço gRPC `huginn-connector-cielo.bifrost.svc.cluster.local`
**E** mapear os campos da requisição para o Protobuf `AuthorizeRequest`

### Cenário 2: Tratamento de Erros de Transporte

**Dado** que o serviço do conector está indisponível (CrashLoopBackOff)
**Quando** tento conectar via gRPC
**Então** devo receber erro `UNAVAILABLE`
**E** acionar o Circuit Breaker para falhar rápido nas próximas chamadas

### Cenário: Observabilidade

**Dado** que o conector é invocado
**Então** métricas de latência e erro da chamada gRPC devem ser monitoradas
**E** logs de erro de comunicação devem ser detalhados

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Protobuf:** Contrato definido em `huginn-grpc-contracts`.
2.  **Load Balancing:** gRPC Round-Robin (client-side) para distribuir entre réplicas do conector.
3.  **ADR Compliance:** Seguir `ADR-HUGINN-09` (Bulkhead).

---

## Dependências

- Deployments dos Conectores (Cielo, Rede, etc.) rodando.

## Referências

- [ADR-HUGINN-09] Bulkhead de Conectores
