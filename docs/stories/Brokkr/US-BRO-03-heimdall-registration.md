# História de Usuário: Registro de Topologia no Heimdall

**ID:** US-BRO-03
**TYPE:** Feature
**Epic:** Core Provisioning
**Componente:** `brokkr-operator`

---

## Descrição

Como **Brokkr Operator**,
Eu quero **notificar o Heimdall quando uma nova célula estiver pronta**,
Para que **ela comece a receber tráfego de clientes**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Registro de Sucesso

**Dado** que a "ubc-02" foi provisionada e os Pods estão `Ready`
**Quando** chamo a API `Register_Topology` do Heimdall
**Então** devo receber um `Ack` de sucesso
**E** atualizar o status do CRD para `Active`

### Cenário 2: Retry em Falha

**Dado** que o Heimdall está indisponível
**Quando** tento registrar
**Então** devo retentar com backoff exponencial
**E** manter a célula em estado `Provisioning` até conseguir o registro

### Cenário: Observabilidade

**Dado** que o registro é tentado
**Então** métricas de latência da chamada gRPC ao Heimdall devem ser coletadas
**E** falhas de registro devem gerar alertas críticos

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Protocolo:** gRPC (Service `TopologyRegistry`).
2.  **Payload:** ID da Célula, Região, Endpoint de Ingress.
3.  **ADR Compliance:** Seguir `ADR-BROKKR-05` (Fase de Publicação).

---

## Dependências

- Serviço Heimdall acessível na rede.

## Referências

- [ADR-BROKKR-05] Provisionamento Atômico
