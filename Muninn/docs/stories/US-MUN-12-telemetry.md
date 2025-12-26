# História de Usuário: Telemetria do SDK

**ID:** US-MUN-12
**TYPE:** Feature
**Epic:** Platform Specifics & DevExp
**Componente:** `muninn-runtime`

---

## Descrição

Como **SRE**,
Eu quero **receber métricas de latência e erros diretamente do cliente**,
Para que **eu tenha visibilidade da "última milha" (rede 4G/WiFi do lojista)**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Envio de Métricas

**Dado** que o SDK processou 10 transações
**Quando** o buffer de métricas enche ou passa o tempo
**Então** ele deve enviar um batch comprimido para o endpoint de telemetria do Bifrost
**Contendo** latência de conexão, códigos de erro de rede e versão do OS

### Cenário 2: Privacidade

**Dado** o envio de dados
**Então** NENHUM dado sensível (PAN, Senha) deve ser incluído na telemetria

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Protocolo:** OTLP (OpenTelemetry) via HTTP/Protobuf.
2.  **Otimização:** Enviar apenas em WiFi ou com baixo consumo de dados.

---

## Dependências

- OTel Collector (US-BIF-10).

## Referências

- [Bifrost.md] Seção 7 - Observabilidade
