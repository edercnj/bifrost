# História: Transações de Voucher (Benefício)

**ID:** STORY-007

## 1. Dependências

| Blocked By | Blocks |
| :--------- | :----- |
| STORY-002  | -      |

## 2. Regras Transversais Aplicáveis

| ID      | Título                              |
| :------ | :---------------------------------- |
| RULE-01 | Regra dos Centavos (Aprovação)      |
| RULE-12 | Formatação de Saldo de Voucher (54) |

## 3. Descrição

Como **Analista de Benefícios**, quero processar transações de Voucher (Meal/Food),
retornando o saldo remanescente do usuário no campo DE 54 (Additional Amounts),
para que o portador possa visualizar quanto ainda possui no cartão impresso no
comprovante (ticket).

Diferente dos cartões bancários, o ecossistema de Voucher (PAT - Programa de
Alimentação do Trabalhador) exige a transparência do saldo a cada transação.

### 3.1 Identificação de Voucher

O simulador identificará transações de voucher através do:

- **Processing Code:** `00` (Purchase).
- **Account Type:** `60` (Client Account / Private Label).

### 3.2 Estrutura do DE 54 (Additional Amounts)

O campo deve seguir estritamente a ISO 8583:1993. É um campo alfanumérico
formado por blocos de 20 caracteres:

`AA TT CCC S NNNNNNNNNNNN`

- **AA (2):** Account Type (`60`).
- **TT (2):** Amount Type (`02` - Current Balance).
- **CCC (3):** Currency Code (`986` - BRL).
- **S (1):** Sign (`C` - Credit/Positive).
- **N (12):** Amount (Saldo atual).

Exemplo: `6002986C000000005000` (Saldo de R$ 50,00).

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Account Type para Voucher definido (`60`).
- [ ] Formato do DE 54 validado.

### DoD Local (Definition of Done)

- [ ] Handler 1200 adaptado para Account Type 60.
- [ ] Gerador de DE 54 implementado.
- [ ] DE 54 presente apenas em aprovações (`00`).

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210 - Voucher):**

| Bit     | Nome             | Formato | Req (1200) | Resp (1210) | Origem / Regra                                     |
| :------ | :--------------- | :------ | :--------- | :---------- | :------------------------------------------------- |
| **MTI** | Message Type     | n 4     | M          | M           | **Generate** (`1210`)                              |
| **3**   | Proc Code        | n 6     | M          | M           | **Echo** (Account Type `60`)                       |
| **39**  | Response Code    | an 2    | -          | M           | **Generate**                                       |
| **54**  | **Add. Amounts** | an...   | -          | C           | **Generate** (Saldo se Aprovada, formato AA TT...) |

## 6. Diagramas

### 6.1 Fluxo de Saldo Voucher

```mermaid
sequenceDiagram
    participant POS
    participant Simulator

    POS->>Simulator: 1200 [ProcCode=006000] (Voucher)

    Simulator->>Simulator: Apply Cents Rule

    alt Approved
        Simulator->>Simulator: Calculate Balance (Simulated)
        Simulator->>Simulator: Format DE 54 ("6002986C...")
        Simulator-->>POS: 1210 (RC 00) [DE 54 Present]
    else Denied
        Simulator-->>POS: 1210 (RC 51) [DE 54 Absent]
    end
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Voucher Aprovado com Retorno de Saldo
  DADO uma transação 1200 de Voucher (Account Type 60)
  QUANDO aprovada com Response Code "00"
  ENTÃO deve incluir o campo DE 54
  E o DE 54 deve iniciar com "6002986C" (Saldo positivo em BRL)
  E deve conter 20 caracteres no total

Cenario: Voucher Recusado sem Saldo
  DADO uma transação 1200 de Voucher
  QUANDO recusada com Response Code "51"
  ENTÃO o campo DE 54 NÃO deve estar presente na resposta

Cenario: Validação de Tipo de Conta
  DADO uma transação 1200 com Account Type "10" (Savings)
  QUANDO processada
  ENTÃO NÃO deve aplicar a lógica de Voucher (sem DE 54, a menos que configurado)
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar `VoucherStrategy` no Handler.
- [ ] [Dev] Criar Builder para campo DE 54 (Additional Amounts).
- [ ] [Test] Unitário: Validar formatação do DE 54 string.
- [ ] [Test] Integração: Validar presença do saldo no response.
