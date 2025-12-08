# História de Usuário: Ingestão de Eventos de Cell e Placement

**ID:** US-HEIM-01
**TYPE:** Feature
**Epic:** Core Topology Publishing
**Componente:** `heimdall-publisher`

---

## Descrição

Como **Heimdall Publisher**,
Eu quero **receber eventos de criação de Cells (Brokkr) e atribuição de Merchant (Vanir)**,
Para que **eu possa manter o estado da topologia atualizado em tempo real**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Nova Cell Ativa

**Dado** que o Brokkr provisionou uma nova Cell "Cell-99"
**Quando** ele publica o evento `CellUp` no RabbitMQ
**Então** o Heimdall deve consumir a mensagem
**E** registrar "Cell-99" como disponível no banco de metadados

### Cenário 2: Atribuição de Home

**Dado** que o Vanir definiu que o Merchant "M-100" pertence à "Cell-99"
**Quando** ele publica o evento `HomeAssigned`
**Então** o Heimdall deve atualizar o registro do Merchant para apontar para "Cell-99"
**E** disparar o processo de regeneração do mapa (US-HEIM-02)

### Cenário: Observabilidade

**Dado** que eventos são ingeridos
**Então** métricas de throughput (eventos/seg) devem ser coletadas
**E** logs de eventos descartados ou malformados devem ser gerados

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Protocolo:** AMQP 0.9.1 (RabbitMQ).
2.  **Idempotência:** Processar o mesmo evento duas vezes não deve corromper o estado.
3.  **Persistência:** Gravar o estado consolidado no YugabyteDB (`heimdall-meta-db`).

---

## Dependências

- RabbitMQ configurado.
- Brokkr e Vanir publicando eventos.

## Referências

- [ADR-HEIMDALL-03] Automated Publishing
