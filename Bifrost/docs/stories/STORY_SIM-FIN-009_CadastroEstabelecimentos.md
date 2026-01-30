# História: API de Cadastro de Estabelecimentos e Terminais

**ID:** SIM-FIN-009

## 1. Dependências

| Blocked By | Blocks      |
| :--------- | :---------- |
| -          | SIM-FIN-002 |

## 2. Regras Transversais Aplicáveis

| ID       | Título           |
| :------- | :--------------- |
| RULE-002 | Regra de Timeout |

## 3. Descrição

Como **DevOps / Developer**, quero uma API CRUD para cadastrar Estabelecimentos (ECs), Terminais (TIDs) e configurar regras de simulação (como Timeouts).

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Contrato de Interface (Swagger/OpenAPI) definido.
- [ ] Definição de banco de dados (Schema) para ECs e TIDs.

### DoD Local (Definition of Done)

- [ ] API implementada e funcional (Create, Read, Update, Delete).
- [ ] Validações de campos obrigatórios implementadas.
- [ ] Testes de integração cobrindo fluxos de sucesso e erro.

## 5. Contratos de Dados (API Contract)

**Recurso:** `/v1/merchants`

| Campo        | Tipo   | Obrigatório | Descrição                                     |
| :----------- | :----- | :---------- | :-------------------------------------------- |
| merchantId   | String | S           | Identificador único do Estabelecimento (MID). |
| name         | String | S           | Nome do Estabelecimento.                      |
| mcc          | String | S           | Merchant Category Code (4 dígitos).           |
| countryCode  | String | S           | Código do País (ex: 076).                     |
| currencyCode | String | S           | Código da Moeda (ex: 986).                    |

**Recurso:** `/v1/merchants/{merchantId}/terminals`

| Campo          | Tipo    | Obrigatório | Descrição                                     |
| :------------- | :------ | :---------- | :-------------------------------------------- |
| terminalId     | String  | S           | Identificador único do Terminal (TID).        |
| timeoutEnabled | Boolean | N           | (Default: false) Se true, força delay de 35s. |

## 6. Diagramas

```mermaid
sequenceDiagram
    participant User
    participant API
    participant DB

    User->>API: POST /v1/merchants (Payload)
    API->>API: Validate Mandatory Fields
    API->>DB: Save Merchant
    API-->>User: 201 Created

    User->>API: POST /v1/merchants/{mid}/terminals (Payload with Timeout=true)
    API->>DB: Save Terminal Config
    API-->>User: 201 Created
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Cadastro de Estabelecimento com Sucesso
  DADO que informo um Merchant ID inédito e MCC válido
  QUANDO submeto o cadastro via API
  ENTÃO o registro deve ser salvo
  E retornada a confirmação 201 Created

Cenario: Configuração de Timeout no Terminal
  DADO que cadastro um Terminal para um Merchant existente
  E informo "timeoutEnabled": true
  OBTENDO sucesso na criação
  QUANDO o simulador receber uma transação para este TID
  ENTÃO deve ocorerr o delay configurado (Regra Global de Timeout)
```

## 8. Sub-tarefas

- [ ] [Dev] Definir Spec OpenAPI para Cadastro.
- [ ] [Dev] Implementar CRUD de Merchant.
- [ ] [Dev] Implementar CRUD de Terminal com flag de Timeout.
- [ ] [Test] Unitário: Validar regras de validação de campos obrigatórios (Merchant/Terminal).
- [ ] [Test] Unitário: Validar lógica de default e persistência de `timeoutEnabled`.
- [ ] [Test] Automatizado: Validar persistência e unicidade de chaves.
- [ ] [Doc] Publicar Swagger.
