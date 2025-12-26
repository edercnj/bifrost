# História de Usuário: Tratamento de Ghost Transactions

**ID:** US-HUG-05
**TYPE:** Feature
**Epic:** Connector Integration
**Componente:** `connector-iso8583`

---

## Descrição

Como **Conector de Adquirente**,
Eu quero **detectar quando uma resposta chega após o timeout do orquestrador**,
Para que **eu possa estornar a transação automaticamente e evitar divergência financeira**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Detecção de Ghost

**Dado** que enviei uma transação para a Adquirente e o Huginn cancelou o contexto (Timeout 15s)
**Quando** recebo a resposta "APROVADA" aos 25s
**Então** devo iniciar imediatamente um fluxo de Desfazimento (Void/Reversal)
**E** emitir um evento `GHOST_REVERSED` para auditoria

### Cenário 2: Sucesso no Estorno

**Dado** que enviei o comando de Void
**Quando** a Adquirente confirma o cancelamento
**Então** o saldo do cliente deve ser restaurado
**E** o incidente deve ser logado como resolvido

### Cenário: Observabilidade

**Dado** que uma transação fantasma é detectada
**Então** um alerta crítico deve ser disparado
**E** logs devem registrar o ID da transação e o tempo de atraso

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Context Cancellation:** Monitorar `ctx.Done()` no handler gRPC.
2.  **Mensageria:** ISO 0400 (Reversal) ou 0202 (Void), dependendo da adquirente.
3.  **ADR Compliance:** Seguir `ADR-HUGINN-06` (Ghost Transactions).

---

## Dependências

- Suporte da Adquirente a estorno automático.

## Referências

- [ADR-HUGINN-06] Ghost Transactions
