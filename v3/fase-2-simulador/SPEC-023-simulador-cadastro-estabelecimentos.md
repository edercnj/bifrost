---
id: SPEC-023
title: "Simulador — Cadastro de Estabelecimentos/Terminais e Regras de Comportamento"
phase: 2
services: [simulador]
depends_on: [SPEC-020]
status: proposed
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
    B --> C{"MID existe e TID pertence ao MID?"}
    C -- "não" --> R["1210 DE 39 = '03'/'58' (inválido)"]
    C -- "sim" --> D{"Config efetiva (TID > MID) tem TIMEOUT?"}
    D -- "sim" --> S["sleep(timeoutSeconds, default 35) ou close conn"]
    S --> E
    D -- "não" --> E["Demais regras (Centavos etc. — SPEC-021)"]
```

O sleep de ~35s é deliberadamente maior que o timeout típico do cliente (~30s no POS; configurável no pool do Huginn), forçando timeout no cliente e o consequente desfazimento (1420 — SPEC-022).

## 7. Contratos

- **Eventos Kafka / ISO 8583:** N/A nesta spec (o efeito das flags aparece nos fluxos ISO das SPEC-021/022).
- **REST (OpenAPI 3.0):**

| Método/Rota | Descrição | Respostas |
| :-- | :-- | :-- |
| `POST /v1/merchants` | Cria estabelecimento | `201`, `400` (validação), `409` (duplicado) |
| `GET /v1/merchants/{merchantId}` | Consulta | `200`, `404` |
| `GET /v1/merchants?flag=TIMEOUT&page=..` | Lista/filtra | `200` |
| `PUT /v1/merchants/{merchantId}` | Atualiza dados/flags | `200`, `404` |
| `DELETE /v1/merchants/{merchantId}` | Remove (soft delete) | `204`, `404` |
| `POST /v1/merchants/{merchantId}/terminals` | Cria terminal | `201`, `400`, `404`, `409` |
| `GET/PUT/DELETE /v1/merchants/{merchantId}/terminals/{terminalId}` | CRUD terminal | `200/204`, `404` |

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

- `behavior`: `NONE | TIMEOUT | DECLINE | CLOSE_CONNECTION`; `declineCode` (ex.: `"05"`) quando `DECLINE`; `timeoutMode`: `SLEEP | CLOSE` (RULE-002 admite responder após o sleep ou encerrar a conexão).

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
- Seeds versionados junto às migrations: ex. `2800000001/TERM0001` (feliz), `TERMTOUT` (TIMEOUT), `MERCHDECL` (DECLINE `05`), perfis de transporte/voucher para a SPEC-024.

## 9. Requisitos Não-Funcionais

Herda [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md); deltas:

- **Latência da API:** < 200ms p99 nos CRUDs.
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
```

## 13. Plano de Entrega

- Fatias sugeridas:
  1. CRUD Merchants + validações (unicidade, CNPJ/CPF, MCC) + OpenAPI publicada.
  2. CRUD Terminals + herança/override de configurações.
  3. Integração com o pipeline ISO: validação MID/TID + RULE-002 (SLEEP e CLOSE) com precedência TID > MID.
  4. Comportamento `DECLINE` + seeds idempotentes + collection de exemplos (Bruno/Postman).
- **DoR:** contrato OpenAPI revisado pelo time do Huginn; matriz de precedência RULE-002 aprovada; lista de seeds canônicos definida.
- **DoD:** cobertura > 90%; testes de integração da matriz de precedência (4 combinações TID×MID); teste automatizado de duração (> 35s); Swagger publicado; seeds validados no compose; 100% das mensagens ISO persistidas.

## 14. Referências

- Fontes legadas: `v1/Bifrost/docs/stories/BIF-001/BIF-001.md` (RULE-002), `v1/Bifrost/docs/stories/BIF-001/STORY-009.md`.
- Documentos v2: [`../../v2/services/huginn.md`](../../v2/services/huginn.md) (circuit breaker por adquirente, SiP), [`../../v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md).
- Specs relacionadas: [SPEC-020](SPEC-020-simulador-socket-echo.md), [SPEC-021](SPEC-021-simulador-vendas-1200.md), [SPEC-022](SPEC-022-simulador-cancelamento-preauth.md).
