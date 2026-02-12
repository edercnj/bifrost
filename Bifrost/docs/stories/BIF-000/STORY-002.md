# História: Engine de Gestão de Bitmaps Primary/Secondary

**ID:** STORY-002

## 1. Dependências

| Blocked By | Blocks               |
| :--------- | :------------------- |
| -          | STORY-005, STORY-006 |

## 2. Regras Transversais Aplicáveis

| ID  | Título |
| :-- | :----- |
| -   | -      |

## 3. Descrição

Como **desenvolvedor da biblioteca ISO 8583**, eu quero uma
engine que gerencie quais campos estão presentes na mensagem
através de um array de 128 bits, ativando automaticamente o
Bit 1 (Continuation Bit) quando qualquer bit entre 65 e 128
for setado, para garantir a correta representação dos bitmaps
primário e secundário.

## 4. Definições de Qualidade Locais

### DoR Local (Definition of Ready)

- [ ] Regra de ativação do Continuation Bit documentada.
- [ ] Formato de saída hexadecimal (16 ou 32 chars) definido.

### DoD Local (Definition of Done)

- [ ] Engine gera bitmap primário e secundário corretamente.
- [ ] Bit 1 é setado automaticamente quando há campos > 64.
- [ ] Conversão BitSet para Hex validada.

### Global Definition of Done (DoD)

- **Cobertura:** > 90% Testes Unitários.
- **Testes Automatizados:** Testes de integração cobrindo fluxos
  de Sucesso, Erro de Negócio e Timeout.
- **Documentação:** Diagrama C4 e Diagrama de Sequência
  atualizados.
- **Persistência:** 100% das Requests e Responses salvas no
  banco.
- **Performance:** < 1s (exceto timeouts forçados).

## 5. Contratos de Dados (Data Contract)

**I/O da Engine de Bitmaps:**

| Direção | Tipo             | Exemplo                            |
| :------ | :--------------- | :--------------------------------- |
| Input   | Lista de índices | `[2, 3, 4, 7, 11, 41]`             |
| Output  | Hex (16 chars)   | `F220000000800000`                 |
| Output  | Hex (32 chars)   | `F220000000800000` + 16 chars ext. |

## 6. Diagramas

```mermaid
flowchart TD
    Input["Lista de Índices"] --> Check{"Algum idx > 64?"}
    Check -- Não --> Primary["Buffer 64 bits"]
    Check -- Sim --> SetBit1["Setar Bit 1"]
    SetBit1 --> Primary
    SetBit1 --> Secondary["Buffer 64 bits (ext)"]
    Primary --> ToHex["Converter para Hex"]
    Secondary --> ToHex
    ToHex --> Output["String Hex 16 ou 32 chars"]
```

## 7. Critérios de Aceite (Gherkin)

```gherkin
Cenario: Geração de Bitmap Primário Simples
  DADO que os campos 3 e 4 estão presentes
  QUANDO gerar o bitmap
  ENTÃO o resultado hex deve ser "3000000000000000"
  E os Bits 3 e 4 devem estar ativos

Cenario: Ativação Automática de Bitmap Secundário
  DADO que o campo 70 está presente
  QUANDO gerar o bitmap
  ENTÃO o primeiro caractere hex deve ser "8" ou maior
  E o Bit 1 deve estar ativo
  E o tamanho total do hex deve ser 32 caracteres
```

## 8. Sub-tarefas

- [ ] [Dev] Implementar lógica de conversão BitSet para Hex.
- [ ] [Test] Validar a regra do "Bit 1" como flag de
      continuidade.
