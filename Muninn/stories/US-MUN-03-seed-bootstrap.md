# História de Usuário: Bootstrapping de Emergência (Seed Nodes)

**ID:** US-MUN-03
**TYPE:** Feature
**Epic:** Connectivity & Routing
**Componente:** `muninn-sdk`

---

## Descrição

Como **Muninn SDK**,
Eu quero **conectar a nós de semente (Seed Nodes) via DNS se a CDN estiver indisponível**,
Para que **o aplicativo não fique inoperante durante falhas regionais de internet**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Fallback com Jitter

**Dado** que a conexão com a CDN falhou repetidamente
**Quando** o SDK decide usar os Seed Nodes
**Então** ele deve aguardar um tempo aleatório (Jitter 0-5s)
**E** resolver o DNS `seed.bifrost.io` para obter um IP de emergência

### Cenário 2: Backoff Exponencial

**Dado** que o primeiro Seed Node também falhou
**Quando** tento o próximo
**Então** devo aplicar um atraso exponencial (2s, 4s, 8s...) antes da nova tentativa

### Cenário: Observabilidade

**Dado** que o fallback para Seed é acionado
**Então** um evento crítico de "BootstrapFallback" deve ser enviado
**E** logs devem registrar a falha da CDN

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **DNS:** Resolução de nomes padrão do sistema operacional.
2.  **Jitter:** `Random(0, 5000ms)` obrigatório para evitar Thundering Herd.
3.  **ADR Compliance:** Seguir `ADR-MUNINN-06` (Seed Nodes) e `ADR-MUNINN-07` (Jitter).

---

## Dependências

- Lista de Seed DNS hardcoded no SDK.

## Referências

- [ADR-MUNINN-06] Seed Nodes (DNS)
- [ADR-MUNINN-07] Jitter & Backoff
