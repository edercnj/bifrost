# História de Usuário: Proxy de Escrita de Eventos (PublishEvent)

**ID:** US-YGG-01
**TYPE:** Feature
**Epic:** Core Data Plane & Connectivity
**Componente:** `yggdrasil-sidecar`

---

## Descrição

Como **desenvolvedor do Huginn**,
Eu quero **publicar eventos de negócio através do Sidecar local**,
Para que **minha aplicação permaneça stateless e desacoplada da topologia do banco de dados**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Publicação com Sucesso

**Dado** que o Huginn está conectado ao Sidecar via gRPC em `localhost:7443`
**E** o payload do evento contém `tenant_id`, `stream_id` e `payload_json` válidos
**Quando** eu chamo o método `PublishEvent`
**Então** o Sidecar deve persistir o evento na tabela `payment_journal` do YugabyteDB
**E** retornar `success: true` com a `current_version` do stream
**E** a latência total deve ser menor que 50ms (P99)

### Cenário 2: Tratamento de Concorrência (Optimistic Locking)

**Dado** que um evento já existe com `version: 5`
**Quando** eu tento publicar um novo evento com `expected_version: 5`
**Então** a operação deve ser aceita e a nova versão será `6`

**Mas** se eu tentar publicar com `expected_version: 4`
**Então** o Sidecar deve retornar erro de `ConcurrencyConflict`
**E** não deve persistir o dado

### Cenário 3: Validação de Schema

**Quando** eu envio um evento sem `tenant_id` ou `payload`
**Então** o Sidecar deve rejeitar a requisição imediatamente (Bad Request)
**E** não deve abrir conexão com o banco

### Cenário: Observabilidade

**Dado** que um evento é publicado
**Então** logs devem registrar o stream_id e sequence_id
**E** métricas de "write_latency" e "events_written" devem ser coletadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Interface gRPC:** Implementar o serviço `EventStore` conforme definido em `ADR-YGGDRASIL-13`.
2.  **Schema de Banco:** Utilizar a tabela `payment_journal` com chave composta `((tenant_id, payment_id) HASH, sequence_id ASC)` conforme `ADR-YGGDRASIL-12`.
3.  **Driver YSQL:** Utilizar driver PostgreSQL (pgx) para comunicação com YugabyteDB.
4.  **Idempotência:** Garantir que retentativas com o mesmo `stream_id` e `sequence_id` não dupliquem dados.

---

## Dependências

- Cluster YugabyteDB operante (`ADR-YGGDRASIL-08`).
- Definição do Protobuf `yggdrasil.events.v1` (`ADR-YGGDRASIL-13`).

## Referências

- [ADR-YGGDRASIL-01] Sidecar Data Plane
- [ADR-YGGDRASIL-12] Schema Físico
- [ADR-YGGDRASIL-13] Contratos gRPC
