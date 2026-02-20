# História: Venda Débito Sub-Adquirente (1200)

**ID:** STORY-010

## 1. Dependências

| Blocked By | Blocks |
| :--------- | :----- |
| STORY-002  | -      |

## 2. Regras Transversais Aplicáveis

| ID      | Título                                 |
| :------ | :------------------------------------- |
| RULE-01 | Regra dos Centavos (Aprovação)         |
| RULE-08 | Tratamento de Campos Privados (Tag 92) |

## 3. Descrição

Como **Facilitador de Pagamentos (Sub-Adquirente)**, quero processar vendas de
débito enviando os dados do estabelecimento final (Sub-Merchant) dentro do campo
privado DE 48 (Tag 92), para que o portador do cartão identifique corretamente
a compra em seu extrato ("Soft Descriptor").

Em arranjos de pagamento, o Adquirente (Credenciadora) processa a transação em
nome do Sub-Adquirente (Facilitador), que por sua vez processa para o Lojista.
Os dados do Lojista devem trafegar na mensagem.

### 3.1 Estrutura da Tag 92 (DE 48)

O campo 48 deve parsear a Tag 92 em formato **TLV**:

| Tag | Len | Value (Estrutura Interna)     |
| :-- | :-- | :---------------------------- |
| 92  | LL  | `01LL[ID]02LL[Name]03LL[MCC]` |

Sub-campos:

- **01 (ID):** CPF/CNPJ do Lojista.
- **02 (Name):** Nome na Fatura (Soft Descriptor).
- **03 (MCC):** Categoria do Lojista real.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Parser TLV recursivo (Tag 92 dentro de DE 48) implementado.
- [ ] Regra de validação: Tag 92 é obrigatória para MIDs configurados como Sub-Adquirentes.

### DoD Local (Definition of Done)

- [ ] Handler 1200 extraindo dados da Tag 92.
- [ ] Log de auditoria registrando o "Sub-Merchant Name".
- [ ] Eco da Tag 92 na resposta.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos de Sucesso,
  Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência atualizados.
- **Persistência:** 100% das Requests e Responses salvas no banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**Mapa de Bits Completo (1200 -> 1210 - Débito Sub):**

| Bit     | Nome          | Formato | Req (1200) | Resp (1210) | Origem / Regra                         |
| :------ | :------------ | :------ | :--------- | :---------- | :------------------------------------- |
| **MTI** | Message Type  | n 4     | M          | M           | **Generate** (`1210`)                  |
| **4**   | Amount        | n 12    | M          | M           | **Echo**                               |
| **48**  | **Add. Data** | ans...  | M          | M           | **Echo** (Deve conter Tag 92 validada) |

**Exemplo Hex Tag 92:**
`921C010E123456780001990206LOJA0103045411`

- Tag 92, Len 28 bytes.
- Tag 01, Len 14 (CNPJ).
- Tag 02, Len 06 (LOJA01).
- Tag 03, Len 04 (5411).

## 6. Diagramas

### 6.1 Fluxo com Soft Descriptor

```mermaid
sequenceDiagram
    participant SubAcq
    participant Simulator

    SubAcq->>Simulator: 1200 (DE 48.92="LOJA01")

    Simulator->>Simulator: Parse TLV
    Simulator->>Simulator: Extract SubName="LOJA01"

    Simulator->>Simulator: Apply Debit Rules

    alt Approved
        Simulator-->>SubAcq: 1210 (Response '00')
    else Tag 92 Missing
        Simulator-->>SubAcq: 1210 (Response '30' - Format Error)
    end
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Débito Sub-Adquirente Valido
  DADO uma transação onde o Merchant é Sub-Adquirente
  E o campo DE 48 contém a Tag 92 corretamente formatada
  QUANDO processada
  ENTÃO deve aprovar com "00"
  E os logs devem indicar que a venda foi para o Sub-Merchant informado

Cenario: Débito Sub-Adquirente sem Identificação do Lojista
  DADO uma transação de Sub-Adquirente
  MAS o campo DE 48 não possui a Tag 92
  QUANDO processada
  ENTÃO deve recusar com "30" (Format Error) ou "58" (Terminal Not Permitted)
  Pois a bandeira exige a identificação do lojista final
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar validador de obrigatoriedade da Tag 92.
- [ ] [Test] Unitário: Parser de Tag 92 complexa.
- [ ] [Test] Integração: Sub-Adquirente envia venda e recebe aprovação.
