# História de Usuário: Gestão de Dead Letter Queues (DLQ)

**ID:** US-HUG-12
**TYPE:** Feature
**Epic:** Operations & Infrastructure
**Componente:** `huginn-core`

---

## Descrição

Como **Operador**,
Eu quero **que eventos falhos sejam enviados para uma DLQ**,
Para que **eu possa reprocessá-los manualmente sem perder dados**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Envio para DLQ

**Dado** que o Huginn falhou ao processar um evento do RabbitMQ 3 vezes (Retry Policy)
**Quando** desiste
**Então** a mensagem deve ser movida para a exchange de DLQ com header `x-death` contendo a razão do erro

### Cenário 2: Reprocessamento (Shovel)

**Dado** mensagens na DLQ
**Quando** corrijo o bug e ativo o plugin Shovel do RabbitMQ
**Então** as mensagens devem voltar para a fila principal e serem processadas com sucesso

### Cenário: Observabilidade

**Dado** que mensagens vão para DLQ
**Então** métricas de volume de DLQ devem disparar alertas
**E** logs devem conter o motivo do descarte

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **RabbitMQ:** Policy `dead-letter-exchange`.
2.  **App:** Não dar `Ack` se falhar, usar `Nack(requeue=false)` após retries.

---

## Dependências

- RabbitMQ (US-BIF-05).

## Referências

- [Bifrost.md] Seção 2.2 - Configurações de Infraestrutura (RabbitMQ)
