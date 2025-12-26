# História de Usuário: Interface Administrativa Local

**ID:** US-YGG-12
**TYPE:** Feature
**Epic:** Operations & DevExp
**Componente:** `yggdrasil-sidecar`

---

## Descrição

Como **Desenvolvedor**,
Eu quero **acessar uma porta local de administração**,
Para que **eu possa ver o estado interno do sidecar (Circuit Breakers abertos, Buffer size)**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Acesso Local

**Dado** que faço `curl localhost:9901/stats` de dentro do Pod
**Então** devo receber um JSON com métricas instantâneas

### Cenário 2: Dump de Config

**Dado** que faço `curl localhost:9901/config_dump`
**Então** devo ver a configuração efetiva carregada em memória

### Cenário: Observabilidade

**Dado** que a interface admin é acessada
**Então** logs de acesso local devem ser gerados (audit trail)
**E** métricas de uso da porta admin devem ser coletadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Segurança:** Bind apenas em `127.0.0.1` (não expor para fora do Pod).
2.  **Endpoints:** `/health`, `/ready`, `/stats`, `/config_dump`.

---

## Dependências

- Nenhuma.

## Referências

- [Yggdrasil.md] Seção 7 - Observabilidade
