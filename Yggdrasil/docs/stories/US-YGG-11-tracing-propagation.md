# História de Usuário: Propagação de Contexto (Tracing)

**ID:** US-YGG-11
**TYPE:** Feature
**Epic:** Operations & DevExp
**Componente:** `yggdrasil-sidecar`

---

## Descrição

Como **SRE**,
Eu quero **que o sidecar propague os headers de tracing (B3/W3C)**,
Para que **eu veja a transação completa desde o Ingress até o Banco de Dados**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Extração e Injeção

**Dado** uma requisição chegando com `traceparent` header
**Quando** o sidecar processa
**Então** ele deve criar um Span filho "yggdrasil-proxy"
**E** injetar o contexto na chamada para o banco de dados (se suportado) ou backend

### Cenário 2: Geração de Trace ID

**Dado** uma requisição sem trace ID
**Então** o sidecar deve gerar um novo e logar

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando


---

## Requisitos Técnicos

1.  **Padrão:** OpenTelemetry (W3C Trace Context).
2.  **Exporter:** OTLP gRPC para o Collector.

---

## Dependências

- OTel Collector (US-BIF-10).

## Referências

- [Bifrost.md] Seção 7 - Observabilidade
