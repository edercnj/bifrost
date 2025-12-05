# História de Usuário: Publicação de Eventos de Ciclo de Vida (RabbitMQ)

**ID:** US-BRO-10
**TYPE:** Feature
**Epic:** Advanced Reliability & Integration
**Componente:** `brokkr-operator`

---

## Descrição

Como **Sindri Controller**,
Eu quero **saber quando uma célula é criada ou destruída**,
Para que **eu possa atualizar o inventário global de capacidade**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Evento CellUp

**Dado** que a "ubc-02" ficou `Ready`
**Quando** o Brokkr finaliza a reconciliação
**Então** ele deve publicar uma mensagem no tópico `brokkr.cell.events`
**Com** payload `{ "event": "CELL_CREATED", "cell_id": "ubc-02", "stamp": "stamp-br-01" }`

### Cenário 2: Evento CellDown

**Dado** que uma célula foi drenada e removida
**Quando** o namespace é deletado
**Então** ele deve publicar `{ "event": "CELL_DELETED", ... }`

### Cenário: Observabilidade

**Dado** que um evento é publicado
**Então** métricas de sucesso de publicação devem ser incrementadas
**E** logs devem conter o ID do evento para rastreabilidade

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Lib:** Cliente AMQP (RabbitMQ).
2.  **Resiliência:** Retry local se o broker estiver indisponível (não bloquear a reconciliação, mas logar erro).

---

## Dependências

- RabbitMQ Cluster (US-BIF-05).

## Referências

- [Brokkr_Service_Map.md] Seção 5 - Tópicos e Filas
