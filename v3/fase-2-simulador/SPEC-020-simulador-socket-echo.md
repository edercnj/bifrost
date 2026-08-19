---
id: SPEC-020
title: "Simulador — Infraestrutura Socket TCP e Echo Test (1804)"
phase: 2
services: [simulador]
depends_on: [SPEC-010, SPEC-011, SPEC-001]
status: proposed
sources:
  - v1/Bifrost/docs/stories/BIF-001/BIF-001.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-001.md
v2_refs:
  - v2/02-padroes-globais.md
  - v2/services/huginn.md
---

# SPEC-020 — Simulador — Infraestrutura Socket TCP e Echo Test (1804)

## 1. Objetivo

Entregar a fundação do `bifrost-simulator`: um servidor Socket TCP compatível com ISO 8583:1993 que aceita conexões persistentes e não-persistentes, aplica framing por header de tamanho e processa mensagens de Network Management (Echo Test, `1804` → `1814`). Toda mensagem recebida e enviada é persistida em PostgreSQL 16 para auditoria e certificação. O simulador é um componente de **teste/homologação** — fica fora do runtime produtivo e será o autorizador sintético usado para certificar o Huginn (v2).

## 2. Valor de Negócio

- **Problema:** hoje não existe um endpoint ISO 8583 controlável para testar o Huginn ponta-a-ponta. Testes contra adquirentes reais (Cielo, Rede) dependem de ambientes de homologação instáveis, lentos e sem determinismo.
- **Beneficiários:** desenvolvedores do Huginn e do b8583, QA/certificação, SRE (testes de resiliência do connection pool e circuit breaker).
- **Métrica de sucesso:** Huginn conecta no simulador via pool TCP persistente, executa health probing por echo (X800/1804) e 100% das mensagens trocadas ficam auditáveis no banco do simulador.

## 3. Escopo

- Servidor TCP com suporte a conexão **persistente** (keep-alive, múltiplas mensagens por conexão) e **não-persistente** (uma mensagem por conexão, close após resposta).
- **Framing:** header de tamanho de 2 bytes (big-endian) precedendo cada mensagem ISO, na leitura e na escrita.
- **Concorrência:** múltiplas conexões simultâneas (NIO/event-loop), sem cross-talk entre respostas.
- **Read timeout** configurável para derrubar conexões zumbi (proteção slowloris).
- Handler de Echo Test: `1804` → `1814`, com echo dos DEs 7, 11, 24 e 70 e geração de DE 39 = `00`.
- Persistência de **100% das requests e responses** (RULE de DoD global do épico BIF-001) na tabela `iso_messages` em PostgreSQL 16.
- Instrumentação OpenTelemetry (traces, métricas, logs estruturados) desde a primeira mensagem.
- `docker-compose` local com simulador + PostgreSQL 16 para desenvolvimento e CI.

## 4. Fora de Escopo

- Transações financeiras `1200/1210` — coberto por [SPEC-021](SPEC-021-simulador-vendas-1200.md).
- Cancelamento/desfazimento `1420` e pré-autorização `1100` — coberto por [SPEC-022](SPEC-022-simulador-cancelamento-preauth.md).
- API REST de cadastro de MID/TID e flags de comportamento — coberto por [SPEC-023](SPEC-023-simulador-cadastro-estabelecimentos.md).
- Sign-on/sign-off e gestão de chaves (Function Codes 801/802) — futuro, se a certificação exigir.
- TLS no socket ISO — o simulador roda em rede de laboratório; mTLS aplica-se apenas à API REST (SPEC-023).

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-001 | Fundação de projeto/CI/observabilidade da fase 0. |
| Spec | SPEC-010 | Biblioteca b8583 (pack/unpack ISO 8583:1993) usada pelo parser do simulador. |
| Spec | SPEC-011 | Dialetos configuráveis do b8583 (o simulador valida o dialeto que o Huginn emite). |
| Serviço/Infra v2 | PostgreSQL 16 | Persistência de logs ISO (substitui o YugabyteDB citado no legado). |
| Serviço/Infra v2 | Huginn (consumidor) | O pool TCP do Huginn com health probing por echo é o cliente-alvo. |

## 6. Arquitetura e Design

O simulador é um serviço Java 21 / Quarkus 3.x standalone (mesmo runtime padrão da plataforma, ver [padrões globais](../../v2/02-padroes-globais.md)), implantado apenas em ambientes de teste/homologação — nunca em Stamp/Cell produtivo. Camadas:

1. **Transport:** servidor NIO com decoder/encoder de framing (2 bytes de length).
2. **Codec:** pack/unpack via `com.bifrost:b8583` com dialeto ISO 8583:1993.
3. **Dispatcher:** roteia por MTI para handlers (`EchoHandler` nesta spec).
4. **Persistence:** repositório `iso_messages` (PostgreSQL 16).

```mermaid
sequenceDiagram
    participant Client as Huginn / Cliente de Teste
    participant Server as Socket Server (NIO)
    participant Handler as EchoHandler
    participant DB as PostgreSQL 16

    Client->>Server: [Len 2 bytes][1804: DE 7, 11, 24, 70]
    Server->>Server: lê length, lê corpo, unpack (b8583)
    Server->>Handler: handle(1804)
    Handler->>DB: INSERT iso_messages (direction=INBOUND)
    Handler->>Handler: monta 1814, ecoa DE 7/11/24/70, DE 39='00'
    Handler->>DB: INSERT iso_messages (direction=OUTBOUND)
    Handler-->>Server: 1814
    Server-->>Client: [Len][1814: DE 39='00']
```

Decisões:

- **Header de 2 bytes big-endian** (`[Len High][Len Low]`), excluindo o próprio header — idêntico ao contrato da STORY-001 e ao esperado pelo pool do Huginn.
- Mensagem incompleta (fim prematuro do stream) é **descartada sem persistência** — não se auditam bytes corrompidos, apenas mensagens parseáveis.
- Persistência síncrona no caminho do echo: o `1814` só é enviado após o INSERT da request, provando que a base está acessível (função de health check do echo).

## 7. Contratos

- **REST:** N/A nesta spec (API REST entra na SPEC-023).
- **Eventos Kafka:** N/A — o simulador não publica eventos; é um sistema fechado de teste.
- **ISO 8583** (ver [`Annex E — Message Class Definitions`](../referencias/iso8583/ISO_8583_2021_Annex_E_Message_Class_Definitions.md) e [`Annex C — Data Elements`](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md)):

**Framing TCP:** `[Len High Byte][Len Low Byte][ISO Message Bytes...]`

**Mapa de bits 1804 → 1814:**

| Bit | Nome | Formato | Req (1804) | Resp (1814) | Origem / Regra |
| :-- | :-- | :-- | :-- | :-- | :-- |
| MTI | Message Type | n 4 | M | M | **Generate** (`1814`) |
| 7 | Transmission Date/Time | n 10 | M | M | **Echo** (valor exato da request) |
| 11 | STAN | n 6 | M | M | **Echo** |
| 24 | Function Code | n 3 | M | M | **Echo** (`831` — Echo Test) |
| 39 | Response Code | an 2 | - | M | **Generate** (`00`) |
| 70 | Network Mgmt Info Code | n 3 | M | M | **Echo** (`301` — Echo Test) |

## 8. Modelo de Dados

PostgreSQL 16 (CloudNativePG em ambientes gerenciados; container simples no docker-compose local):

```sql
CREATE TABLE iso_messages (
    id            BIGINT GENERATED ALWAYS AS IDENTITY,
    direction     TEXT        NOT NULL CHECK (direction IN ('INBOUND','OUTBOUND')),
    mti           CHAR(4)     NOT NULL,
    stan          CHAR(6),
    terminal_id   VARCHAR(8),
    merchant_id   VARCHAR(15),
    response_code CHAR(2),
    raw_payload   BYTEA       NOT NULL,
    parsed_fields JSONB       NOT NULL,
    connection_id UUID        NOT NULL,
    trace_id      TEXT,
    received_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (id, received_at)
) PARTITION BY RANGE (received_at);

CREATE INDEX idx_iso_messages_stan ON iso_messages (stan, received_at);
```

- Particionamento diário por `received_at`; retenção de 30 dias (ambiente de teste), com `DROP PARTITION` agendado.
- Modelo append-only (somente INSERT), alinhado ao padrão da plataforma.

## 9. Requisitos Não-Funcionais

Herda os padrões de [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md); deltas:

- **Latência:** resposta do echo em < 1s p99 (DoD global do épico BIF-001), incluindo os dois INSERTs.
- **Concorrência:** mínimo de 100 conexões simultâneas sem degradação nem cross-talk.
- **Disponibilidade:** best-effort (ambiente de teste); sem SLO formal, mas restart limpo em < 10s.
- **Throughput:** 500 TPS sustentados em laboratório (suficiente para testes de carga do Huginn).

## 10. Segurança

- Componente de laboratório: **nunca** exposto à internet nem implantado em Stamp/Cell produtivo; acesso restrito à rede de teste (NetworkPolicy).
- Sem dados reais de portador: apenas PANs de teste — ainda assim, `parsed_fields` mascara o PAN (BIN + 4 últimos) por higiene PCI-DSS e para evitar vazamento de massa de teste.
- Segredos (credenciais de banco) via mecanismo padrão da plataforma (referenciar SPEC-004); nada hardcoded no docker-compose além de defaults locais.
- Ameaça específica: exaustão de conexões (slowloris) — mitigada por read timeout e limite máximo de conexões.

## 11. Observabilidade

- **Traces (OTel):** um span por mensagem (`iso.mti`, `iso.stan`, `iso.response_code`, `net.connection.id`); propagação de `trace_id` gravado em `iso_messages`.
- **Métricas (OTel):** `simulator_connections_active`, `simulator_messages_total{mti,response_code}`, `simulator_message_duration_seconds{mti}`, `simulator_framing_errors_total`.
- **Logs:** estruturados (JSON), com MTI, STAN e connection id; payload completo apenas em nível DEBUG.
- **Alertas/Dashboards:** dashboard "Simulador — Socket" com taxa de echo, erros de framing e conexões ativas; alerta se echo falhar em ambiente de certificação ativo.

## 12. Critérios de Aceite

```gherkin
Cenário: Processamento de Echo Test com sucesso
  Dado que o simulador está rodando na porta TCP configurada
  Quando recebo uma mensagem 1804 com os campos mandatórios (7, 11, 24, 70)
  Então devo responder com uma mensagem 1814
  E o Response Code (DE 39) deve ser "00"
  E os campos DE 7, DE 11, DE 24 e DE 70 devem ser idênticos aos recebidos

Cenário: Persistência de logs de auditoria
  Dado que recebi um Echo Test válido
  Quando processo a resposta
  Então devo salvar a request e a response na tabela iso_messages
  E os registros devem conter timestamp, MTI, payload bruto e campos parseados

Cenário: Mensagem malformada (length header errado)
  Dado que o cliente envia um length header indicando 500 bytes
  Mas envia apenas 10 bytes e fecha a conexão
  Quando o servidor tenta ler o corpo
  Então deve detectar o fim prematuro e descartar a mensagem incompleta
  E não deve persistir log de mensagem corrompida

Cenário: Concorrência sem cross-talk
  Dado que 10 clientes enviam mensagens 1804 simultaneamente
  Quando o servidor processa as requisições
  Então deve responder corretamente a todas as 10 conexões
  E cada resposta deve corresponder ao STAN da respectiva request

Cenário: Conexão persistente com múltiplos echos
  Dado uma conexão TCP persistente aberta
  Quando envio 3 mensagens 1804 em sequência na mesma conexão
  Então devo receber 3 respostas 1814 na mesma conexão, na ordem
  E a conexão deve permanecer aberta após as respostas
```

## 13. Plano de Entrega

- Fatias sugeridas:
  1. Servidor TCP + encoder/decoder de framing (2 bytes).
  2. Integração b8583 (unpack/pack 1804/1814) + `EchoHandler`.
  3. Persistência `iso_messages` + migrations (Flyway).
  4. Instrumentação OTel + docker-compose local.
  5. Testes de carga/concorrência.
- **DoR:** porta TCP definida; dialeto b8583 do simulador definido; schema `iso_messages` aprovado; SPEC-010/011 disponíveis como dependência Maven.
- **DoD:** cobertura > 90% em testes unitários; testes de integração com pacote binário real (sucesso, malformada, concorrência); 100% das mensagens persistidas; `docker compose up` sobe simulador + PostgreSQL prontos para uso; diagramas atualizados.

## 14. Referências

- Fontes legadas: `v1/Bifrost/docs/stories/BIF-001/BIF-001.md`, `v1/Bifrost/docs/stories/BIF-001/STORY-001.md`.
- Norma: [`../referencias/iso8583/ISO_8583_2023_Main_Document.md`](../referencias/iso8583/ISO_8583_2023_Main_Document.md), [`Annex E`](../referencias/iso8583/ISO_8583_2021_Annex_E_Message_Class_Definitions.md).
- Documentos v2: [`../../v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md), [`../../v2/services/huginn.md`](../../v2/services/huginn.md).
