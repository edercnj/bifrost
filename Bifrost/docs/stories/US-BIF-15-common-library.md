# História de Usuário: Biblioteca Base (bifrost-go-common)

**ID:** US-BIF-15
**TYPE:** Feature
**Epic:** Developer Experience
**Componente:** `bifrost-go-common`

---

## Descrição

Como **Desenvolvedor Go**,
Eu quero **uma biblioteca compartilhada com utilitários padrão (Logging, Tracing, Metrics)**,
Para que **eu não precise reimplementar boilerplate em cada microsserviço**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Logging Padronizado

**Dado** que importo `bifrost/log`
**Quando** chamo `log.Info("msg", zap.String("tenant", "t1"))`
**Então** a saída deve ser um JSON estruturado com `trace_id` injetado automaticamente do contexto

### Cenário 2: Middleware gRPC

**Dado** que inicio um servidor gRPC
**Quando** uso o `bifrost.NewServer()`
**Então** ele deve vir pré-configurado com Interceptors de Prometheus, OTel Tracing e Recovery Panic

### Cenário: Observabilidade

**Dado** que utilizo a lib
**Então** logs devem ter trace_id injetado automaticamente
**E** métricas de runtime (Go) devem ser expostas por padrão

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Libs:** Zap (Log), Prometheus Client (Metrics), OTel Go (Tracing).
2.  **Design:** Modular (não forçar dependências desnecessárias).

---

## Dependências

- Nenhuma.

## Referências

- [Bifrost_Service_Map.md] Seção 6 - SDKs e Bibliotecas Internas
