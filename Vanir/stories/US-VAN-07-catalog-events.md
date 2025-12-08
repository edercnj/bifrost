# História de Usuário: Publicação de Eventos de Catálogo (RabbitMQ)

**ID:** US-VAN-07
**TYPE:** Feature
**Epic:** Propagation & Consistency
**Componente:** `vanir-core`

---

## Descrição

Como **Catalog Service (Stamp)**,
Eu quero **receber eventos sempre que um Merchant for criado ou alterado no Vanir**,
Para que **eu possa atualizar meu banco de dados local e servir transações com baixa latência**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Publicação de Evento

**Dado** que um Merchant foi criado com sucesso no DB do Vanir
**Quando** a transação é finalizada
**Então** o Vanir deve publicar uma mensagem `merchant.created` no RabbitMQ
**Com** o payload completo do Merchant em formato JSON

### Cenário 2: Garantia de Entrega

**Dado** que o RabbitMQ está temporariamente indisponível
**Quando** o Vanir tenta publicar
**Então** ele deve reter a mensagem em um buffer local (ou tabela Outbox)
**E** tentar reenviar até receber um ACK do broker (At-Least-Once Delivery)

### Cenário: Observabilidade

**Dado** que um evento é publicado
**Então** logs devem confirmar o envio para o RabbitMQ
**E** métricas de "events_published" devem ser incrementadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Formato:** CloudEvents JSON (`ADR-VANIR-22`).
2.  **Exchange:** Tipo `Topic` (`bifrost.vanir.events`).
3.  **Routing Key:** `merchant.created`, `merchant.updated`, etc.
4.  **Pattern:** Transactional Outbox é recomendado para garantir atomicidade entre DB e Broker.

---

## Dependências

- RabbitMQ Cluster configurado.

## Referências

- [ADR-VANIR-22] Event-Driven Replication
