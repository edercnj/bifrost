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

Como **DevOps / Developer**, quero uma API CRUD para cadastrar Estabelecimentos
(ECs), Terminais (TIDs) e configurar regras de simulação (como Timeouts).

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Contrato de Interface (Swagger/OpenAPI) definido.
- [ ] Definição de banco de dados (Schema) para ECs e TIDs.

### DoD Local (Definition of Done)

- [ ] API implementada e funcional (Create, Read, Update, Delete).
- [ ] Validações de campos obrigatórios implementadas.
- [ ] Testes de integração cobrindo fluxos de sucesso e erro.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (API Contract)

**Recurso:** `/v1/merchants` (`POST`, `PUT`, `GET`)

| Campo                    | Tipo    | Obrigatório | Descrição                                             | Origem / Exemplo (Recibo)                      |
| :----------------------- | :------ | :---------- | :---------------------------------------------------- | :--------------------------------------------- |
| **merchantId**           | String  | S           | Identificador único do Estabelecimento (EC).          | `EC: 2807643730`                               |
| **type**                 | Enum    | S           | Tipo de Pessoa (`PF`, `PJ`).                          | -                                              |
| **documentNumber**       | String  | S           | CPF (11) ou CNPJ (14).                                | `CNPJ: 00.000.955/0240-80`                     |
| **legalName**            | String  | S           | Razão Social (PJ) ou Nome Completo (PF).              | `EDER CELESTE NUNES JUNIOR`                    |
| **tradeName**            | String  | S           | Nome Fantasia (usado no recibo/fatura).               | Ex: `CIELO`, `MERCADO DO ZÉ`                   |
| **status**               | Enum    | S           | Status do lojista (`ACTIVE`, `SUSPENDED`, `BLOCKED`). | -                                              |
| **mcc**                  | String  | S           | Merchant Category Code (4 dígitos).                   | Define Ramo de Atividade (ex: `5411`)          |
| **currencyCode**         | String  | S           | Código da Moeda (ISO 4217).                           | Default: `986` (BRL)                           |
| **isSubAcquirer**        | Boolean | N           | Define se é um Sub-Adquirente.                        | Default: `false`. Usado para regras de Tag 92. |
| **countryCode**          | String  | S           | Código do País (ISO 3166).                            | Default: `076` (BRA)                           |
| **website**              | String  | N           | Site do estabelecimento (PJ).                         | -                                              |
| **birthDate**            | Date    | C           | Data de Nascimento (Obrigatório se PF).               | -                                              |
| **motherName**           | String  | C           | Nome da Mãe (Obrigatório se PF).                      | -                                              |
| **foundationDate**       | Date    | C           | Data de Fundação (Obrigatório se PJ).                 | -                                              |
| **address.street**       | String  | S           | Logradouro.                                           | -                                              |
| **address.number**       | String  | S           | Número.                                               | -                                              |
| **address.complement**   | String  | N           | Complemento.                                          | -                                              |
| **address.neighborhood** | String  | S           | Bairro.                                               | -                                              |
| **address.city**         | String  | S           | Cidade.                                               | Important for Data Analytics                   |
| **address.state**        | String  | S           | Estado (UF).                                          | Ex: `SP`                                       |
| **address.zipCode**      | String  | S           | CEP.                                                  | -                                              |

**Recurso:** `/v1/merchants/{merchantId}/terminals` (`POST`, `GET`)

| Campo              | Tipo    | Obrigatório | Descrição                                         | Origem / Exemplo (Recibo)     |
| :----------------- | :------ | :---------- | :------------------------------------------------ | :---------------------------- |
| **terminalId**     | String  | S           | Identificador único do Terminal (TID).            | `Número da máquina: 25431550` |
| **status**         | Enum    | S           | Status do terminal (`ACTIVE`, `BLOCKED`).         | -                             |
| **model**          | String  | N           | Modelo do Terminal.                               | Ex: `POS Android`, `TEF`      |
| **serialNumber**   | String  | N           | Número de Série Físico.                           | -                             |
| **timeoutEnabled** | Boolean | N           | (Default: `false`) Se `true`, força delay de 35s. | Regra de Simulação            |
| **capabilities**   | List    | N           | Lista de capacidades (Chip, Magstripe, NFC).      | `Leitura de chip`             |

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
- [ ] [Test] Unitário: Validar regras de validação de campos obrigatórios
  (Merchant/Terminal).
- [ ] [Test] Unitário: Validar lógica de default e persistência de
  `timeoutEnabled`.
- [ ] [Test] Automatizado: Validar persistência e unicidade de chaves.
- [ ] [Doc] Publicar Swagger.
