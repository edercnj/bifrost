# História de Usuário: Rate Limiting do Seed Server

**ID:** US-HEIM-11
**TYPE:** Feature
**Epic:** Operations & Analytics
**Componente:** `heimdall-seed-server`

---

## Descrição

Como **SRE**,
Eu quero **proteger o Seed Server contra abuso e DDoS**,
Para que **ele permaneça disponível para bootstrapping legítimo mesmo sob ataque**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Limite por IP

**Dado** um IP fazendo muitas requisições
**Quando** excede 10 req/s
**Então** o servidor deve retornar 429 Too Many Requests

### Cenário 2: Whitelist de Emergência

**Dado** um parceiro crítico
**Quando** configuro seu CIDR na whitelist
**Então** ele não deve sofrer rate limit

### Cenário: Observabilidade

**Dado** que o rate limit atua
**Então** logs devem registrar o IP bloqueado e o motivo
**E** métricas de 429 devem ser expostas com label de região

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Middleware:** Implementar no Gin/Fiber ou usar Nginx Sidecar.
2.  **Store:** Redis/Dragonfly para contadores distribuídos (se houver múltiplas réplicas).

---

## Dependências

- Dragonfly (US-BIF-11) opcional.

## Referências

- [ADR-HEIMDALL-07] Seed Nodes
