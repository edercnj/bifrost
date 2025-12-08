# História de Usuário: Recuperação e Drenagem de Buffer (SiP Drain)

**ID:** US-YGG-06
**TYPE:** Feature
**Epic:** Resilience & Offline Mode (SiP)
**Componente:** `yggdrasil-sidecar`

---

## Descrição

Como **Operador do Sistema**,
Eu quero **que os dados acumulados offline sejam sincronizados automaticamente quando o banco voltar**,
Para que **a consistência do sistema seja restaurada sem intervenção manual**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Início da Drenagem

**Dado** que o Circuit Breaker fechou (Banco recuperado)
**E** existem arquivos no buffer do SiP
**Quando** o Sidecar entra no estado `DRAINING`
**Então** ele deve iniciar uma goroutine de background para ler os eventos do disco
**E** enviá-los para o YugabyteDB

### Cenário 2: Rate Limiting

**Dado** que há 1 milhão de eventos acumulados
**Quando** a drenagem inicia
**Então** o envio deve ser limitado a X eventos/segundo (configurável)
**Para que** o banco não seja derrubado novamente por um pico de tráfego (Thundering Herd)

### Cenário 3: Ordem e Integridade

**Quando** os eventos são drenados
**Então** eles devem ser inseridos na mesma ordem em que foram recebidos (FIFO por Tenant)
**E** o arquivo de buffer só deve ser deletado após o ACK de sucesso do banco

### Cenário: Observabilidade

**Dado** que a drenagem ocorre
**Então** logs devem registrar o progresso da sincronização
**E** métricas de "sip_drained_events" devem ser incrementadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Worker Assíncrono:** O processo de drenagem não deve bloquear a aceitação de novas requisições (Live Traffic).
2.  **Prioridade:** O tráfego "Live" tem prioridade sobre o tráfego de "Drain".
3.  **Controle de Fluxo:** Implementar Token Bucket para rate limit de ingestão.
4.  **Visibilidade:** Logar progresso da drenagem ("Drained 1000/5000 events").

---

## Dependências

- US-YGG-05 (Buffer em Disco).

## Referências

- [ADR-YGGDRASIL-11] Stand-in Processing (SiP)
