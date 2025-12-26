# História de Usuário: Analytics de Acesso à Topologia

**ID:** US-HEIM-09
**TYPE:** Feature
**Epic:** Operations & Analytics
**Componente:** `heimdall-seed-server`

---

## Descrição

Como **Product Manager**,
Eu quero **saber quantos dispositivos estão baixando a topologia e de quais regiões**,
Para que **eu possa planejar a expansão de capacidade**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Logs Estruturados

**Dado** que um SDK baixa o mapa do Seed Server
**Quando** a requisição é servida
**Então** o servidor deve logar um JSON com `merchant_id`, `device_id`, `client_ip_region`, `sdk_version`

### Cenário 2: Ingestão de Logs da CDN

**Dado** que a maioria do tráfego fica na CDN
**Quando** o Logpush da CDN envia logs para o Object Storage
**Então** um job deve ingerir esses logs no Loki/BigQuery para análise unificada

### Cenário: Observabilidade

**Dado** que a pipeline de analytics roda
**Então** métricas de atraso na ingestão devem ser monitoradas
**E** alertas de falha no Logpush devem ser configurados

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Privacidade:** Anonimizar IP do cliente se necessário.
2.  **Ferramenta:** Loki para logs em tempo real, BigQuery para histórico.

---

## Dependências

- Stack de Observabilidade (US-BIF-10).

## Referências

- [Heimdall.md] Seção 7 - Observabilidade
