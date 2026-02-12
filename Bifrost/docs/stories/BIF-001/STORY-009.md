# História: API de Cadastro de Estabelecimentos e Terminais

**ID:** STORY-009

## 1. Dependências

| Blocked By | Blocks    |
| :--------- | :-------- |
| -          | STORY-002 |

## 2. Regras Transversais Aplicáveis

| ID      | Título                   |
| :------ | :----------------------- |
| RULE-14 | Unicidade de Merchant ID |
| RULE-15 | Validação de CPF/CNPJ    |

## 3. Descrição

Como **DevOps / Developer**, quero uma API RESTful para gerenciar o cadastro de
Estabelecimentos (ECs) e Terminais (TIDs) no simulador, permitindo a configuração
dinâmica de regras de comportamento (como Timeouts e Soft Descriptors) sem necessidade
de acesso direto ao banco de dados.

O simulador precisa conhecer os estabelecimentos para:

1.  Validar se o `Card Acceptor ID` (DE 42) existe.
2.  Validar se o `Terminal ID` (DE 41) pertence ao EC.
3.  Aplicar regras específicas (ex: Timeout, MCC Permitido).

### 3.1 Arquitetura da API

- **Protocolo:** HTTP/1.1 (REST).
- **Formato:** JSON.
- **Autenticação:** Basic Auth ou API Key (Internal).
- **Documentação:** OpenAPI 3.0 (Swagger).

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Contrato OpenAPI (Swagger) definido.
- [ ] Modelo de Dados (Relacional ou NoSQL) definido.

### DoD Local (Definition of Done)

- [ ] CRUD de Merchants (`/merchants`) implementado.
- [ ] CRUD de Terminais (`/merchants/{id}/terminals`) implementado.
- [ ] Validação de CNPJ/CPF e Unicidade de ID.
- [ ] Collection do Postman exportada.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (API Contract)

**Recurso:** `POST /v1/merchants`

**Request:**

```json
{
  "merchantId": "2800000001",
  "document": "12345678000199",
  "legalName": "Simulated Store LTDA",
  "tradeName": "SimStore",
  "mcc": "5411",
  "address": {
    "street": "Rua Exemplo",
    "number": "100",
    "city": "Sao Paulo",
    "state": "SP",
    "zip": "01000-000",
    "country": "076"
  },
  "configurations": {
    "forceTimeout": false,
    "allowedMccs": ["*"]
  }
}
```

**Validation Rules:**

- `merchantId`: Deve ser único. Max 15 chars.
- `mcc`: Deve ser numérico, 4 dígitos.
- `document`: Deve passar na validação de dígito verificador (luhn/mod11).

**Recurso:** `POST /v1/merchants/{merchantId}/terminals`

**Request:**

```json
{
  "terminalId": "TERM0001",
  "model": "SmartPOS",
  "serialNumber": "SN123456",
  "configurations": {
    "forceTimeout": true, // Overrides merchant config
    "timeoutSeconds": 35
  }
}
```

## 6. Diagramas

### 6.1 Fluxo de Cadastro

```mermaid
sequenceDiagram
    participant Client
    participant API
    participant DB

    Client->>API: POST /merchants
    API->>API: Validate Document (CNPJ)
    API->>DB: Check Duplicate ID

    alt Exists
        DB-->>API: Found
        API-->>Client: 409 Conflict
    else New
        API->>DB: Insert Merchant
        API-->>Client: 201 Created
    end
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Cadastro de Novo Estabelecimento
  DADO um payload de Merchant válido com ID inédito
  QUANDO submeto ao endpoint POST /merchants
  ENTÃO deve persistir os dados
  E retornar HTTP 201 com o recurso criado

Cenario: Tentativa de Duplicidade de ID
  DADO um Merchant já cadastrado com ID "100"
  QUANDO tento cadastrar outro Merchant com ID "100"
  ENTÃO deve rejeitar com HTTP 409 Conflict
  E retornar mensagem "Merchant ID already exists"

Cenario: Cadastro de Terminal com Timeout
  DADO um Merchant existente
  QUANDO cadastro um Terminal com "forceTimeout": true
  ENTÃO o terminal deve ser salvo com essa flag
  E transações futuras para este terminal devem sofrer latência
```

## 8. Sub-tarefas

- [ ] [Dev] Definir Spec OpenAPI para Cadastro.
- [ ] [Dev] Implementar CRUD de Merchant.
- [ ] [Dev] Implementar CRUD de Terminal com flag de Timeout.
- [ ] [Test] Unitário: Validar regras de validação de campos obrigatórios
      (Merchant/Terminal).
- [ ] [Test] Unitário: Validar lógica de default e persistência de
      `timeoutEnabled`.
- [ ] [Test] Automatizado: Validar persistência e unicidade de chaves.
- [ ] [Doc] Publicar Swagger.
