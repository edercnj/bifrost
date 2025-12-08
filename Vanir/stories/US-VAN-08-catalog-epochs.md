# História de Usuário: Gestão de Epochs e Consistência Eventual

**ID:** US-VAN-08
**TYPE:** Feature
**Epic:** Propagation & Consistency
**Componente:** `vanir-core`

---

## Descrição

Como **Sistema Distribuído**,
Eu quero **versionar as alterações do catálogo (Epochs)**,
Para que **os consumidores possam detectar se estão desatualizados e solicitar resincronização**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Incremento de Epoch

**Dado** que o Epoch atual é 100
**Quando** ocorre qualquer alteração de escrita no Vanir
**Então** o Epoch global deve ser incrementado para 101
**E** incluído no header do evento publicado

### Cenário 2: Detecção de Lag

**Dado** que o Stamp recebeu um evento com Epoch 105
**Mas** seu estado local está no Epoch 100
**Então** o Stamp sabe que perdeu (ou ainda não processou) os eventos 101-104
**E** pode disparar um alerta ou solicitar Full Sync

### Cenário: Observabilidade

**Dado** que o Epoch é incrementado
**Então** logs devem registrar a nova versão
**E** métricas de "current_epoch" devem ser expostas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Sequencialidade:** O Epoch deve ser monotonicamente crescente.
2.  **Storage:** Armazenar o Epoch atual em uma tabela de controle singleton no YugabyteDB.
3.  **Header:** Incluir `bifrost-epoch` em todas as mensagens RabbitMQ.

---

## Dependências

- US-VAN-07 (Publicação de Eventos).

## Referências

- [Vanir.md] Seção 5.1 (Modelo de Consistência)
