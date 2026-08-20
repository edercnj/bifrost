---
id: SPEC-023
title: "Simulador — Cadastro de Estabelecimentos/Terminais e Regras de Comportamento"
phase: 2
services: [simulador]
depends_on: [SPEC-020]
status: ready
sources:
  - v1/Bifrost/docs/stories/BIF-001/BIF-001.md
  - v1/Bifrost/docs/stories/BIF-001/STORY-009.md
v2_refs:
  - v2/services/huginn.md
  - v2/02-padroes-globais.md
---

# SPEC-023 — Simulador — Cadastro de Estabelecimentos/Terminais e Regras de Comportamento

## 1. Objetivo

Entregar a API REST (OpenAPI 3.0) de cadastro de Estabelecimentos (MID) e Terminais (TID) do `bifrost-simulator`, com **flags de comportamento** (`TIMEOUT`, `DECLINE` etc.) que tornam o autorizador sintético programável por cenário. Inclui a implementação da **Regra de Timeout (RULE-002)** — sleep de ~35s com precedência TID > MID — e seeds de massa de teste, permitindo cenários determinísticos para certificar o circuit breaker e o Stand-in Processing (SiP) do Huginn.

## 2. Valor de Negócio

- **Problema:** para testar resiliência (timeout → desfazimento → circuit breaker aberto → SiP) é preciso que terminais/estabelecimentos específicos se comportem mal **sob demanda**, sem redeploy nem acesso direto ao banco do simulador.
- **Beneficiários:** QA/certificação e SRE do Huginn (Resilience4j, bulkheads, SiP), desenvolvedores que precisam de massa de teste reproduzível.
- **Métrica de sucesso:** um teste automatizado cadastra um TID com flag `TIMEOUT` via API, dispara uma venda e observa o Huginn estourar timeout (~30s), enviar 1420 e abrir o circuito — tudo sem intervenção manual.

## 3. Escopo

- API REST/JSON documentada em OpenAPI 3.0: CRUD de Merchants (`/v1/merchants`) e Terminals (`/v1/merchants/{merchantId}/terminals`).
- Validações: unicidade de `merchantId` (max 15 chars) e de `terminalId` por merchant; CPF/CNPJ com dígito verificador (mod 11); MCC numérico de 4 dígitos.
- Flags de comportamento por MID e por TID: `TIMEOUT` (sleep configurável, default 35s), `DECLINE` (força DE 39 configurável), `CLOSE_CONNECTION` (encerra o socket sem responder).
- **Regra de Timeout (RULE-002)** aplicada no pipeline transacional (hook criado na SPEC-021), **antes de qualquer outra regra de negócio**.
- Integração do pipeline ISO com o cadastro: validação de existência do MID (DE 42) e de vínculo TID→MID (DE 41).
- Endpoints de consulta (GET, paginação e filtro por flag) para inspeção de massa.
- **Seeds** de massa de teste (merchants/terminais canônicos por cenário) aplicados via migration/import idempotente no startup e no docker-compose.
- Autenticação da API por API Key (ambiente interno de teste).

## 4. Fora de Escopo

- Console/UI de administração — futuro (fase de tooling), se necessário.
- Regras de comportamento por PAN/BIN — a decisão por valor já é coberta pela Regra dos Centavos ([SPEC-021](SPEC-021-simulador-vendas-1200.md)).
- Sincronização do cadastro do simulador com o Master Data produtivo (Vanir) — o simulador é isolado por design.
- Perfis de produto especiais (transporte/voucher/sub-adquirência) usam este cadastro, mas suas validações são da [SPEC-024](SPEC-024-simulador-produtos-especiais.md).

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-020 | Runtime do simulador, persistência e observabilidade base. |
| Spec | SPEC-021 (soft) | O hook RULE-002 do pipeline 1200 consome as flags deste cadastro. |
| Serviço/Infra v2 | PostgreSQL 16 | Tabelas `merchants` e `terminals`. |
| Serviço/Infra v2 | Huginn (consumidor) | Circuit breaker e SiP do Huginn são os alvos da certificação. |

## 6. Arquitetura e Design

API Quarkus REST (SmallRye OpenAPI) no mesmo processo do simulador, porta HTTP separada da porta ISO/TCP. O pipeline transacional consulta o cadastro com cache in-memory curto (TTL 5s) para não penalizar a latência de autorização.

### 6.1 Regra de Timeout — RULE-002 (extraída de BIF-001, verbatim)

> Se um TID (terminal) ou MID (estabelecimento) estiver configurado com a flag `TIMEOUT`, o simulador deve forçar um `sleep` de **35 segundos** antes de responder (ou encerrar a conexão, configurável). A regra de timeout deve ser aplicada **antes de qualquer outra regra de negócio**. A **flag do TID tem prioridade sobre a flag do MID**.

Cenários de aplicação (fonte de verdade do épico):

| Flag no TID | Flag no MID | Aplica timeout? |
| :-- | :-- | :-- |
| Não | Sim | **Não** — a configuração do TID (sem flag) prevalece sobre o MID |
| Sim | Não | **Sim** |
| Sim | Sim | **Sim** |
| Não | Não | Não |

Ou seja: a configuração do terminal **sobrescreve** a do estabelecimento (`forceTimeout` do terminal "overrides merchant config", STORY-009); o MID só define o default quando o terminal não declara a própria configuração.

```mermaid
flowchart TD
    A["1200 recebido"] --> B["Resolve TID (DE 41) e MID (DE 42) no cadastro"]
    B --> C{"MID (DE 42) existe e está ativo?"}
    C -- "não" --> R03["1210 DE 39 = '03' (Invalid Merchant)"]
    C -- "sim" --> C2{"TID (DE 41) existe e pertence ao MID?"}
    C2 -- "não" --> R58["1210 DE 39 = '58' (Not Permitted to Terminal)"]
    C2 -- "sim" --> D{"Config efetiva (TID > MID) tem TIMEOUT?"}
    D -- "sim" --> S["sleep(timeoutSeconds, default 35) ou close conn"]
    S --> E
    D -- "não" --> E["Demais regras (Centavos etc. — SPEC-021)"]
```

O sleep de ~35s é deliberadamente maior que o timeout típico do cliente (~30s no POS; configurável no pool do Huginn), forçando timeout no cliente e o consequente desfazimento (1420 — SPEC-022).

## 7. Contratos

- **Eventos Kafka / ISO 8583:** N/A nesta spec (o efeito das flags aparece nos fluxos ISO das SPEC-021/022).
- **REST (OpenAPI 3.0):**

Regras gerais do contrato:

- **Autenticação:** header `X-API-Key` obrigatório em todas as rotas; ausente/inválida ⇒ `401` (problem+json).
- **Paginação:** query `page` (default `0`) e `size` (default `20`, máx `100`); resposta em envelope `{ "content": [...], "page": 0, "size": 20, "totalElements": 42 }`.
- **Erros:** corpo `application/problem+json` (RFC 7807): `{ "type": "about:blank", "title": "...", "status": 400, "detail": "...", "errors": [{ "field": "document", "message": "invalid check digit" }] }`.
- **Content-Type:** `application/json; charset=utf-8` em requests e responses.

| Método/Rota | Descrição | Respostas |
| :-- | :-- | :-- |
| `POST /v1/merchants` | Cria estabelecimento | `201` (recurso criado + `Location`), `400` (validação), `401`, `409` (duplicado) |
| `GET /v1/merchants/{merchantId}` | Consulta | `200`, `401`, `404` |
| `GET /v1/merchants?flag=TIMEOUT&page=0&size=20` | Lista/filtra por flag de comportamento | `200` (envelope paginado), `401` |
| `PUT /v1/merchants/{merchantId}` | Atualiza dados/flags (substituição integral do recurso) | `200`, `400`, `401`, `404` |
| `DELETE /v1/merchants/{merchantId}` | Remove (soft delete: `active=false`) | `204`, `401`, `404` |
| `POST /v1/merchants/{merchantId}/terminals` | Cria terminal | `201`, `400`, `401`, `404` (merchant), `409` (TID duplicado no merchant) |
| `GET/PUT/DELETE /v1/merchants/{merchantId}/terminals/{terminalId}` | CRUD terminal | `200`/`204`, `400`, `401`, `404` |

**Exemplo — `POST /v1/merchants`:**

```json
{
  "merchantId": "2800000001",
  "document": "12345678000199",
  "legalName": "Simulated Store LTDA",
  "tradeName": "SimStore",
  "mcc": "5411",
  "address": { "street": "Rua Exemplo", "number": "100", "city": "Sao Paulo", "state": "SP", "zip": "01000-000", "country": "076" },
  "configurations": { "behavior": "NONE", "forceTimeout": false, "allowedMccs": ["*"] }
}
```

**Exemplo — `POST /v1/merchants/{merchantId}/terminals`:**

```json
{
  "terminalId": "TERM0001",
  "model": "SmartPOS",
  "serialNumber": "SN123456",
  "configurations": {
    "behavior": "TIMEOUT",
    "forceTimeout": true,
    "timeoutSeconds": 35,
    "timeoutMode": "SLEEP"
  }
}
```

**Exemplos de resposta:**

`201 Created` (POST /v1/merchants) — echo do recurso + metadados, header `Location: /v1/merchants/2800000001`:

```json
{
  "merchantId": "2800000001",
  "document": "12345678000199",
  "legalName": "Simulated Store LTDA",
  "tradeName": "SimStore",
  "mcc": "5411",
  "address": { "street": "Rua Exemplo", "number": "100", "city": "Sao Paulo", "state": "SP", "zip": "01000-000", "country": "076" },
  "configurations": { "behavior": "NONE", "forceTimeout": false, "allowedMccs": ["*"] },
  "active": true,
  "createdAt": "2026-08-20T12:00:00Z",
  "updatedAt": "2026-08-20T12:00:00Z"
}
```

`400 Bad Request` (CNPJ inválido, problem+json):

```json
{
  "type": "about:blank",
  "title": "Validation failed",
  "status": 400,
  "detail": "1 field(s) failed validation",
  "errors": [{ "field": "document", "message": "invalid check digit (mod 11)" }]
}
```

`409 Conflict` (duplicidade):

```json
{
  "type": "about:blank",
  "title": "Conflict",
  "status": 409,
  "detail": "Merchant ID already exists"
}
```

### 7.1 Flags de comportamento — enum exaustivo

Campo `configurations.behavior` (aplicável a Merchant **e** Terminal):

| `behavior` | Semântica exata |
| :-- | :-- |
| `NONE` | Nenhum comportamento forçado; a transação segue o pipeline normal (validações + Regra dos Centavos). É o default quando `configurations` existe sem `behavior`. |
| `TIMEOUT` | **Sleep não-bloqueante de `timeoutSeconds` (default 35s) ANTES de qualquer outra regra de negócio** (RULE-002). Ao fim do sleep: `timeoutMode=SLEEP` ⇒ processa o pipeline normalmente e responde (o DE 39 final reflete as demais regras); `timeoutMode=CLOSE` ⇒ encerra o socket sem responder. |
| `DECLINE` | Responde imediatamente com DE 39 = `declineCode` (default `"05"`), **sem** avaliar a Regra dos Centavos; RRN gerado, DE 38 ausente. |
| `CLOSE_CONNECTION` | Encerra o socket imediatamente ao rotear a transação, sem sleep e sem resposta (simula queda abrupta do autorizador). |

Campos de `configurations` (todos opcionais; validados pela API):

| Campo | Tipo / Faixa | Default | Observação |
| :-- | :-- | :-- | :-- |
| `behavior` | enum acima | `NONE` | Um único comportamento por configuração |
| `timeoutSeconds` | inteiro `1`..`120` | `35` | Só relevante com `behavior=TIMEOUT` |
| `timeoutMode` | `SLEEP` \| `CLOSE` | `SLEEP` | Só relevante com `behavior=TIMEOUT` |
| `declineCode` | `an 2` (código DE 39 válido) | `"05"` | Só relevante com `behavior=DECLINE` |
| `forceTimeout` | boolean | `false` | **Legado STORY-009:** `true` equivale a `behavior=TIMEOUT`; aceito por compatibilidade de payload e normalizado na persistência |
| `allowedMccs` | array de `n 4` ou `["*"]` | `["*"]` | Consumido pelos perfis da SPEC-024 |

### 7.2 Precedência e ordem de avaliação no pipeline ISO

**Precedência TID > MID (RULE-002):** se o terminal possui objeto `configurations` próprio (mesmo com `behavior=NONE`), a configuração do MID é **integralmente ignorada**; a do MID vale somente quando o terminal não declara `configurations`. A matriz de 4 combinações da §6.1 é o teste canônico.

Ordem de avaliação (fixa, antes da Regra dos Centavos da SPEC-021):

1. MID (DE 42) inexistente ou `active=false` ⇒ DE 39 = `03` (Invalid Merchant).
2. TID (DE 41) inexistente, `active=false` ou vinculado a outro MID ⇒ DE 39 = `58` (Transaction Not Permitted to Terminal).
3. Resolve configuração efetiva (TID > MID).
4. `behavior=CLOSE_CONNECTION` ⇒ fecha socket. `behavior=TIMEOUT` ⇒ sleep e, conforme `timeoutMode`, fecha ou segue.
5. `behavior=DECLINE` ⇒ responde `declineCode`.
6. `behavior=NONE` ⇒ demais regras (Centavos, produtos especiais etc.).

## 8. Modelo de Dados

```sql
CREATE TABLE merchants (
    merchant_id   VARCHAR(15) PRIMARY KEY,
    document      VARCHAR(14) NOT NULL,
    legal_name    TEXT        NOT NULL,
    trade_name    TEXT,
    mcc           CHAR(4)     NOT NULL,
    address       JSONB       NOT NULL,
    configurations JSONB      NOT NULL DEFAULT '{}'::jsonb, -- behavior, forceTimeout, allowedMccs...
    active        BOOLEAN     NOT NULL DEFAULT true,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE terminals (
    terminal_id    VARCHAR(8)  NOT NULL,
    merchant_id    VARCHAR(15) NOT NULL REFERENCES merchants (merchant_id),
    model          TEXT,
    serial_number  TEXT,
    configurations JSONB       NOT NULL DEFAULT '{}'::jsonb,
    active         BOOLEAN     NOT NULL DEFAULT true,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (merchant_id, terminal_id)
);

CREATE INDEX idx_terminals_tid ON terminals (terminal_id);
```

- Sem particionamento (baixo volume); retenção indefinida (massa de teste).
- Validação do enum `behavior` na camada de API (JSONB não carrega CHECK); payload persistido já normalizado (`forceTimeout` → `behavior=TIMEOUT`).
- **Seeds canônicos** (versionados junto às migrations Flyway, aplicação idempotente por chave natural):

| `merchantId` | `terminalId` | Configuração | Propósito |
| :-- | :-- | :-- | :-- |
| `2800000001` | `TERM0001` | `NONE` / `NONE` | Caminho feliz |
| `2800000002` | `TERMTOUT` | MID `NONE`, TID `TIMEOUT` (SLEEP, 35s) | RULE-002 linha "TID sim / MID não" |
| `2800000003` | `TERM0003` | MID `TIMEOUT`, TID **sem** `configurations` | Herança do MID (timeout aplica) |
| `2800000004` | `TERMNORM` | MID `TIMEOUT`, TID `NONE` | Precedência TID > MID (timeout **não** aplica) |
| `2800000005` | `TERMCLOS` | TID `TIMEOUT` com `timeoutMode=CLOSE` | Queda após sleep |
| `2800000006` | `TERMDECL` | TID `DECLINE` (`declineCode="05"`) | Recusa forçada |
| `2800000007` | `TERMDROP` | TID `CLOSE_CONNECTION` | Queda abrupta sem sleep |
| `2800000008` | `TERM0008` | perfil transporte (`allowedMccs: ["4111","4789"]`) | SPEC-024 |
| `2800000009` | `TERM0009` | perfil voucher / sub-adquirente | SPEC-024 |

## 9. Requisitos Não-Funcionais

Herda [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md); deltas:

- **Latência da API:** < 200ms p99 nos CRUDs, a 50 req/s sustentados.
- **Impacto no hot path ISO:** lookup de cadastro (com cache TTL 5s) adiciona < 5ms p99 à autorização.
- **Precisão do timeout:** sleep de `timeoutSeconds` com desvio < 500ms (asserções de duração nos testes dependem disso).
- **Propagação de flags:** alteração via API refletida no pipeline em no máximo 5s (TTL do cache).

## 10. Segurança

- API acessível apenas na rede de laboratório; autenticação por API Key (rotacionável via segredo padrão da plataforma — referenciar SPEC-004).
- CPF/CNPJ de massa de teste são sintéticos; ainda assim tratados como dado pessoal em logs (LGPD): logar apenas `merchantId`.
- Ameaça específica: abuso da flag `TIMEOUT` esgotando threads do simulador — mitigada tratando o sleep em scheduler não-bloqueante (event-loop livre) e limitando transações simultâneas em espera.

## 11. Observabilidade

- **Métricas:** `simulator_registry_requests_total{route,status}`, `simulator_behavior_applied_total{behavior,source="TID|MID"}`, `simulator_forced_timeouts_active` (gauge), `simulator_unknown_merchant_total`.
- **Traces:** span de lookup do cadastro dentro do trace da transação, com atributos `sim.behavior` e `sim.behavior_source`.
- **Logs:** aplicação de comportamento forçado sempre logada (TID, MID, behavior, duração) — evidência para os relatórios de certificação.
- **Dashboard:** "Simulador — Comportamentos" cruzando flags ativas e timeouts aplicados; alerta se houver timeout forçado ativo fora de janela de teste de resiliência.

## 12. Critérios de Aceite

```gherkin
Cenário: Cadastro de novo estabelecimento
  Dado um payload de Merchant válido com ID inédito
  Quando submeto ao endpoint POST /v1/merchants
  Então deve persistir os dados e retornar HTTP 201 com o recurso criado

Cenário: Tentativa de duplicidade de ID
  Dado um Merchant já cadastrado com ID "100"
  Quando tento cadastrar outro Merchant com ID "100"
  Então deve rejeitar com HTTP 409 Conflict
  E retornar mensagem "Merchant ID already exists"

Cenário: Documento inválido
  Dado um payload de Merchant com CNPJ de dígito verificador inválido
  Quando submeto ao endpoint POST /v1/merchants
  Então deve rejeitar com HTTP 400 e apontar o campo "document"

Cenário: Cadastro de terminal com timeout
  Dado um Merchant existente
  Quando cadastro um Terminal com "behavior": "TIMEOUT"
  Então o terminal deve ser salvo com essa flag
  E transações futuras para este terminal devem sofrer latência forçada

Cenário: Timeout aplicado por flag no TID
  Dado que o TID "TERMTOUT" está configurado com flag TIMEOUT
  E o MID correspondente está sem flag
  Quando envio uma transação 1200 com DE 41 = "TERMTOUT"
  Então o simulador deve aguardar pelo menos 35 segundos antes de responder
  E a resposta deve ser processada normalmente após o atraso

Cenário: Precedência TID sobre MID (MID com flag, TID sem)
  Dado que o MID "MERCHTOUT" está configurado com flag TIMEOUT
  Mas o TID da transação NÃO possui a flag TIMEOUT
  Quando envio uma transação 1200 para esse TID/MID
  Então o simulador NÃO deve aplicar a regra de timeout
  E deve responder em menos de 1 segundo

Cenário: Timeout antes de qualquer outra regra
  Dado um TID com flag TIMEOUT e uma transação com valor terminando em ",51"
  Quando a transação é processada
  Então o sleep de 35 segundos ocorre antes da avaliação da Regra dos Centavos
  E a resposta final ainda reflete o DE 39 "51"

Cenário: Transação de estabelecimento não cadastrado
  Dado um DE 42 que não existe no cadastro
  Quando envio uma transação 1200
  Então o simulador deve recusar com código de estabelecimento inválido
  E registrar o evento em métrica de merchant desconhecido

Cenário: Seeds disponíveis após o startup
  Dado o simulador iniciado via docker-compose
  Quando consulto GET /v1/merchants
  Então a massa canônica de teste (perfis feliz, TIMEOUT e DECLINE) deve existir
  E reexecutar o startup não deve duplicar os seeds

Cenário: DECLINE força o código configurado
  Dado o TID "TERMDECL" configurado com behavior DECLINE e declineCode "05"
  E uma transação 1200 com valor terminando em ",00" (aprovaria pela Regra dos Centavos)
  Quando processada
  Então a resposta deve ter DE 39 = "05"
  E NÃO deve conter Auth Code (DE 38)

Cenário: CLOSE_CONNECTION encerra o socket sem resposta
  Dado o TID "TERMDROP" configurado com behavior CLOSE_CONNECTION
  Quando envio uma transação 1200 para esse TID
  Então a conexão TCP deve ser encerrada sem nenhum frame de resposta
  E a request deve estar persistida em iso_messages

Cenário: Timeout com modo CLOSE
  Dado o TID "TERMCLOS" com behavior TIMEOUT e timeoutMode CLOSE
  Quando envio uma transação 1200
  Então o simulador deve aguardar timeoutSeconds e encerrar a conexão sem responder

Cenário: TID pertencente a outro MID
  Dado o TID "TERM0001" vinculado ao MID "2800000001"
  Quando envio uma transação 1200 com DE 41 = "TERM0001" e DE 42 = "2800000002"
  Então devo responder com DE 39 = "58" (Not Permitted to Terminal)

Cenário: Propagação de alteração de flag em até 5 segundos
  Dado um TID sem flag que acabou de receber behavior TIMEOUT via PUT
  Quando envio uma transação para esse TID após 5 segundos
  Então a regra de timeout deve ser aplicada (cache TTL expirado)

Cenário: Criação concorrente duplicada
  Dado dois POST /v1/merchants simultâneos com o mesmo merchantId inédito
  Quando processados
  Então exatamente um deve responder 201
  E o outro deve responder 409
```

## 13. Plano de Entrega

Fatias nomeadas (tamanhos: P = pequena, M = média, G = grande):

| Fatia | Escopo | Tamanho |
| :-- | :-- | :-- |
| S1 — CRUD Merchants | Rotas + validações (unicidade, CNPJ/CPF mod 11, MCC) + problem+json + paginação + `X-API-Key` + OpenAPI publicada | M |
| S2 — CRUD Terminals | Rotas aninhadas + normalização `forceTimeout` → `behavior` + herança/override de `configurations` | P |
| S3 — Pipeline ISO + RULE-002 | Lookup com cache TTL 5s, ordem de avaliação (§7.2: `03`, `58`), TIMEOUT `SLEEP`/`CLOSE` não-bloqueante, precedência TID > MID | G |
| S4 — DECLINE/CLOSE + seeds | Comportamentos `DECLINE` e `CLOSE_CONNECTION` + seeds canônicos idempotentes + collection de exemplos (Bruno/Postman) | P |

- **DoR (verificável antes de iniciar S1):**
  - [ ] Contrato OpenAPI (rotas, códigos, problem+json da §7) revisado pelo time do Huginn.
  - [ ] Matriz de precedência RULE-002 (4 combinações TID×MID, §6.1) e ordem de avaliação `03`/`58` (§7.2) aprovadas.
  - [ ] Lista de seeds canônicos (§8) definida e congelada para a certificação.
- **DoD (verificável ao concluir S4):**
  - [ ] Cobertura > 90% (relatório da CI).
  - [ ] Testes de integração da matriz de precedência (4 combinações TID×MID) verdes.
  - [ ] Teste automatizado de duração: resposta com flag TIMEOUT chega após ≥ 35s (desvio < 500ms).
  - [ ] Swagger publicado no endpoint `/q/openapi`; seeds validados no compose (reexecução sem duplicar).
  - [ ] 100% das mensagens ISO persistidas (inclusive nas transações com `CLOSE`).

## 14. Referências

- Fontes legadas: `v1/Bifrost/docs/stories/BIF-001/BIF-001.md` (RULE-002), `v1/Bifrost/docs/stories/BIF-001/STORY-009.md`.
- Documentos v2: [`../../v2/services/huginn.md`](../../v2/services/huginn.md) (circuit breaker por adquirente, SiP), [`../../v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
- Specs relacionadas: [SPEC-020](SPEC-020-simulador-socket-echo.md), [SPEC-021](SPEC-021-simulador-vendas-1200.md), [SPEC-022](SPEC-022-simulador-cancelamento-preauth.md).
