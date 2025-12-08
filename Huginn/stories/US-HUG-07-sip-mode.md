# História de Usuário: Operação em Modo SiP (Offline)

**ID:** US-HUG-07
**TYPE:** Feature
**Epic:** High Availability & Resilience
**Componente:** `huginn-core`

---

## Descrição

Como **Huginn Orchestrator**,
Eu quero **continuar aceitando transações mesmo quando o banco de dados principal está fora do ar**,
Para que **o varejo não pare de vender**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Detecção de Falha

**Dado** que o Sidecar detectou falha no YugabyteDB (Circuit Breaker Aberto)
**Quando** envio uma nova transação
**Então** o Sidecar deve gravar no buffer de disco local (PVC)
**E** retornar `202 Accepted` imediatamente

### Cenário 2: Recuperação (Draining)

**Dado** que o banco voltou
**Quando** o worker de drenagem processa o buffer
**Então** as transações pendentes devem ser inseridas no banco
**E** o sistema deve voltar ao estado `HEALTHY`

### Cenário: Observabilidade

**Dado** que o modo SiP é ativado
**Então** o status de saúde deve indicar "Degraded"
**E** métricas de transações em buffer devem ser monitoradas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Segurança:** O buffer em disco deve ser criptografado.
2.  **Rate Limit:** A drenagem não pode derrubar o banco novamente (Throttling).
3.  **ADR Compliance:** Seguir `ADR-HUGINN-08` (SiP).

---

## Dependências

- Yggdrasil Sidecar gerenciando o PVC e a máquina de estados.

## Referências

- [ADR-HUGINN-08] Stand-in Processing (SiP)
