---
id: SPEC-010
title: "b8583 — Engine Core de Parsing/Packing ISO 8583"
phase: 1
services: [b8583]
depends_on: [SPEC-002]
status: proposed
sources:
  - v1/Bifrost/docs/stories/BIF-000/BIF-000.md
  - v1/Bifrost/docs/stories/BIF-000/STORY-001.md
  - v1/Bifrost/docs/stories/BIF-000/STORY-002.md
  - v1/Bifrost/docs/stories/BIF-000/STORY-003.md
  - v1/Bifrost/docs/stories/BIF-000/STORY-004.md
  - v1/Bifrost/docs/stories/BIF-000/STORY-005.md
  - v1/Bifrost/docs/stories/BIF-000/STORY-006.md
v2_refs:
  - v2/services/huginn.md
  - v2/02-padroes-globais.md
---

# SPEC-010 — b8583 — Engine Core de Parsing/Packing ISO 8583

## 1. Objetivo

Entregar o núcleo da biblioteca **b8583** (`com.bifrost:b8583`, Java 21): uma engine robusta, performática e reutilizável de *parsing* (unpack) e *packing* (pack) de mensagens ISO 8583, abstraindo a complexidade de serialização de bytes brutos em objetos de negócio e vice-versa. A biblioteca é agnóstica a regras de negócio (autorização, roteamento) e foca exclusivamente na integridade estrutural da mensagem, validação forte de tipos e eficiência de processamento — é o "coração" ISO 8583 consumido pelo [Huginn](../../v2/services/huginn.md) e pelo Simulador.

> **Nota de transformação:** as stories legadas BIF-000 já assumiam biblioteca JAR/Java. Esta spec consolida esse legado para **Java 21** (records, sealed interfaces, pattern matching), alinhado ao runtime do Huginn (Java 21 / Quarkus 3.x).

## 2. Valor de Negócio

- **Problema:** sem uma engine própria, cada conector de adquirente reimplementa serialização ISO 8583 ad-hoc, com bugs de offset, padding e encoding que corrompem mensagens financeiras e são difíceis de diagnosticar em produção.
- **Beneficiários:** desenvolvedores do Huginn (conector ISO 8583/TCP), do Simulador de adquirentes e de futuras integrações; SRE (erros tipados com contexto aceleram diagnóstico de mensagens malformadas).
- **Métrica de sucesso:** roundtrip pack→unpack sem perda para 100% dos vetores de teste; P99 de pack/unpack de mensagem completa < 5ms; cobertura de testes unitários > 95%; zero dependências de frameworks pesados.

## 3. Escopo

- **Interfaces core:** `IsoMessage` (MTI + mapa de campos, `getField`/`hasField`), `Packager` (contrato que une registry + encodings), `IsoPacker`, `IsoUnpacker`, `IsoCursor`, `IsoBitmap`, `IsoFormatter`, `MessageTypeIndicator`.
- **Tipos primitivos ISO** com validação forte de charset: `a`, `n`, `s`, `an`, `as`, `ns`, `ans`, `b`, `z`, `x+n` (RULE-004).
- **Encodings:** ASCII, EBCDIC, BCD (packed, 2 dígitos/byte) e binário puro, configuráveis por componente da mensagem — MTI, bitmap, prefixo e dados (RULE-001).
- **Padding/alinhamento por tipo:** `n`/`x+n` right-justified com `'0'` à esquerda; `a`/`an`/`ans` left-justified com `' '` à direita; `z` com nibble `'F'` à direita; `b` sem padding (tamanho exato).
- **Bitmaps automáticos:** primário (bits 1–64), secundário (bits 65–128) com auto-set/auto-clear do Bit 1 (Continuation Bit) e extensibilidade para terciário (bits 129–192, Bit 65) sem redesign (RULE-003).
- **Prefixos de comprimento:** FIXED, LVAR, LLVAR, LLLVAR, LLLLVAR, com prefixo em ASCII ou BCD.
- **Dicionário de Data Elements** (`DataElementRegistry`) com as 128 definições base e suporte a campos compostos: posicional (DE-43, DE-54), TLV (DE-48), BER-TLV/EMV (DE-55) e sub-bitmap (DE-127).
- **Processador de MTI:** decomposição em versão/classe/função/origem, matching request↔response (`1200`→`1210`, `1420`→`1430`, `1804`→`1814`).
- **Engine pack/unpack thread-safe:** packagers imutáveis e compartilháveis entre threads (RULE-005); performance P99 < 5ms por mensagem completa.
- **Exceptions tipadas com nome do campo** e contexto (posição do cursor, bit em processamento, dados brutos): `InvalidMTIException`, `InvalidBitmapException`, `InvalidFieldValueException`, `FieldOverflowException`, `InvalidLengthPrefixException`, `UnexpectedEndOfMessageException`, `UnknownFieldException`, `MissingMtiException`, `DuplicateFieldException`.
- Modos de validação **STRICT** (lança exceção) e **LENIENT** (warning e continua) no unpack.

## 4. Fora de Escopo

- Carregamento de dialetos via JSON/XML, suporte multi-versão de MTI (X-notation) e utilitários de dump/mascaramento → **SPEC-011**.
- Dialeto Cielo (packager completo, subcampos e golden files) → **SPEC-012**.
- Transporte TCP, connection pool, keep-alive e X800 echo test → responsabilidade do conector ISO 8583 do Huginn (v2, seções 3.10/3.11 do serviço).
- Detokenização de PAN/Track2 e criptografia de PIN block → conector ISO 8583 do Huginn (ambiente PCI DSS).

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-002 | Fundação da fase (estrutura de repositório, CI, convenções de build da plataforma) |
| Serviço/Infra v2 | [Huginn](../../v2/services/huginn.md) | Consumidor primário da lib (`com.bifrost:b8583`) no conector ISO 8583 |
| Norma | [ISO 8583:2021 — Annex C](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md) | Referência normativa do dicionário de Data Elements |

## 6. Arquitetura e Design

A b8583 é uma biblioteca **sem dependências pesadas** (sem framework de DI, sem I/O de rede), empacotada como JAR e consumida dentro do deployment `huginn-core` em cada Cell. Nenhum componente novo de topologia é introduzido — a lib roda in-process.

**Camadas (bottom-up, espelhando as stories BIF-000):**

| Camada | Componentes | Origem |
| :-- | :-- | :-- |
| Tipos e formatação | `IsoFieldType`, `IsoFormatter` (padding, charset, encoding por tipo) | STORY-001 |
| Bitmaps | `IsoBitmap`, `IsoBitmapParser` (MSB-first, auto Bit 1, hex ↔ bytes) | STORY-002 |
| Dicionário | `DataElementRegistry`, `DataElementDef`, `SubElementParser` (Positional/Tlv/BerTlv/Bitmapped), `RegistryBuilder` | STORY-003 |
| MTI | `MessageTypeIndicator` + enums `MtiVersion`, `MtiClass`, `MtiFunction`, `MtiOrigin` | STORY-004 |
| Engine | `IsoPacker`, `IsoUnpacker`, `IsoCursor`, `IsoMessage` | STORY-005/006 |

```mermaid
flowchart LR
    Caller["Huginn / Simulador"] --> Packer["IsoPacker.pack(mti, fields)"]
    Caller --> Unpacker["IsoUnpacker.unpack(bytes)"]
    Packer --> MTI["MessageTypeIndicator"]
    Packer --> Bitmap["IsoBitmap"]
    Packer --> Registry["DataElementRegistry"]
    Packer --> Formatter["IsoFormatter"]
    Unpacker --> Cursor["IsoCursor"]
    Unpacker --> Registry
    Unpacker --> Formatter
    Unpacker --> Msg["IsoMessage"]
```

**Decisões de design:**

1. **Imutabilidade (RULE-005):** `DataElementRegistry`/packagers são imutáveis após `build()`; um único packager por dialeto é compartilhado por todas as threads do conector. `IsoMessage` é mutável apenas durante construção.
2. **Cursor explícito:** o `IsoUnpacker` navega o buffer via `IsoCursor` (`read`, `peek`, `remaining`, `ensureRemaining`) — invariante: qualquer leitura além do buffer lança `UnexpectedEndOfMessageException` imediatamente, com posição e campo corrente.
3. **Bit numbering MSB-first:** bit `N` mapeado por `byteIndex = (N-1)/8`, `bitMask = 0x80 >> ((N-1)%8)`. Bit 1 é reservado (gerenciado automaticamente) — tentativa de set manual lança `IllegalArgumentException`.
4. **Ordem canônica de serialização:** MTI → bitmap(s) → campos em ordem crescente de bit (2..128), obrigatória para o unpack.
5. **Buffer management:** pré-cálculo do tamanho máximo (`4 + 16/32 + Σ maxLength`) com `ByteBuffer`/`ByteArrayOutputStream`; sem alocação por campo no hot path.

## 7. Contratos

- **REST:** N/A — biblioteca embarcada, sem endpoints.
- **Eventos Kafka:** N/A — sem mensageria.
- **ISO 8583:**
  - Registry base cobre os bits 2–128 conforme [`Annex C`](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md) — ex.: DE-2 (PAN, `n..19` LLVAR), DE-3 (Processing Code, `n 6` FIXED), DE-4 (Amount, `n 12` FIXED), DE-35 (Track 2, `z..37` LLVAR), DE-48 (`ans..999` LLLVAR, TLV), DE-55 (EMV, BER-TLV LLLVAR), DE-64/128 (MAC, `b 8`).
  - MTIs suportados no core: todos os 4 dígitos válidos `[V][C][F][O]`, com matching por incremento do dígito de função (`x200`→`x210`, `x220`→`x230`, `x420`→`x430`, `x800`→`x810`).
  - Exemplo canônico de pack (STORY-005): `1200` + bitmap `7224048008C08000` + DE-2..DE-49 = mensagem de 119 bytes; `1804` com DE-70 gera bitmap secundário automático (`8220000001000000` + `0400000000000000`).

**API pública (assinaturas load-bearing):**

```java
byte[] IsoPacker.pack(String mti, Map<Integer, String> fields);
IsoMessage IsoUnpacker.unpack(byte[] raw);
record DataElementDef(int bitNumber, String name, IsoFieldType format,
    int maxLength, LengthType lengthType, Encoding encoding,
    String description, SubElementParser subElementParser) {}
```

## 8. Modelo de Dados

N/A — biblioteca stateless, sem persistência própria. O registro de transações (`payment_events`) permanece no Huginn (v2 §3.6).

## 9. Requisitos Não-Funcionais

Herdar padrões de [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md). Deltas específicos:

| Requisito | Alvo |
| :-- | :-- |
| Latência pack/unpack (mensagem completa) | **P99 < 5ms** (contribui para o span `huginn.serialize`/`huginn.deserialize` do budget de 200ms do authorize) |
| Thread-safety | Packagers imutáveis; pack/unpack concorrentes sem lock global |
| Cobertura de testes | **> 95%** (biblioteca core — acima do padrão global) |
| Dependências | Zero frameworks pesados; apenas JDK 21 |
| Alocação | Sem alocação excessiva no hot path (buffer pré-dimensionado) |

## 10. Segurança

- **PCI-DSS:** a engine nunca escreve conteúdo de campos em log por conta própria; mensagens de exceção citam **número do bit e posição**, nunca o valor completo de DE-2 (PAN), DE-35/45 (trilhas) ou DE-52 (PIN block). Dump com mascaramento é entregue na SPEC-011.
- **Robustez contra entrada hostil (referenciar SPEC-004):** o unpack lida com bytes externos potencialmente malformados — prefixo de comprimento é validado contra `maxLength` (`InvalidLengthPrefixException`) antes de qualquer alocação, prevenindo *over-read* e alocação descontrolada; buffer truncado falha rápido com `UnexpectedEndOfMessageException`.
- Sem segredos, sem mTLS próprio — a lib não abre conexões.

## 11. Observabilidade

- A lib não emite métricas diretamente (sem dependências); expõe **hooks de instrumentação** (callback de duração de pack/unpack e contadores de erro por tipo de exceção) que o Huginn conecta aos spans `huginn.serialize`/`huginn.deserialize` e ao histogram `huginn_phase_duration_seconds{phase}` (v2 §3.9).
- Exceções carregam contexto estruturado (bit, posição, tamanho lido) para logs do consumidor sem dados sensíveis.

## 12. Critérios de Aceite

```gherkin
Cenário: Formatação de valor monetário (n 12)
  Dado o valor decimal "150.50"
  Quando formatado para o campo ISO tipo n com tamanho 12
  Então o resultado deve ser "000000015050"

Cenário: Rejeição de caractere inválido para tipo n
  Dado o valor "12A45"
  Quando formatado para campo ISO tipo n com tamanho 10
  Então deve lançar exceção informando o caractere inválido e o nome do campo

Cenário: Encoding BCD para campo numérico ímpar
  Dado o valor "123"
  Quando formatado para campo ISO tipo n com encoding BCD
  Então o resultado binário deve ser 0x01 0x23

Cenário: Ativação automática de bitmap secundário
  Dado que o campo 70 está presente
  Quando gerar o bitmap
  Então o Bit 1 deve estar ativo automaticamente
  E o tamanho total do hex deve ser 32 caracteres
  E o bitmap secundário deve ter o Bit 70 ativo

Cenário: Desativar campo e reverificar bitmap
  Dado que os campos 3, 4 e 70 estão presentes
  E o Bit 1 está ativo
  Quando eu desativar o campo 70
  Então o Bit 1 deve ser automaticamente desativado
  E o tamanho hex deve ser 16 caracteres

Cenário: Rejeição de tentativa de setar Bit 1 manualmente
  Dado um bitmap vazio
  Quando eu tentar setar o bit 1 manualmente
  Então deve lançar IllegalArgumentException
  E a mensagem deve informar que o Bit 1 é gerenciado automaticamente

Cenário: Matching de request para response
  Dado o MTI "1200"
  Quando chamar toResponse()
  Então o MTI resultante deve ser "1210"

Cenário: Validação de MTI inválido
  Dado o MTI "12AB"
  Quando a engine tentar processar
  Então deve disparar InvalidMTIException
  E informar que o MTI deve conter apenas dígitos

Cenário: Montagem de mensagem 1200 com campos LLVAR e LLLVAR
  Dado MTI="1200", DE-2="4111111111111111" e DE-48="DADOS ADICIONAIS"
  Quando eu chamar o método pack
  Então o prefixo LLVAR do DE-2 deve ser "16"
  E o prefixo LLLVAR do DE-48 deve ser correto
  E os campos devem estar na ordem numérica dos bits

Cenário: Erro ao pack com valor inválido
  Dado MTI="1200" e DE-3="ABCDEF" (não numérico)
  Quando eu chamar o método pack
  Então deve lançar InvalidFieldValueException
  E a mensagem deve indicar "Field 3: Expected numeric"

Cenário: Parse de mensagem com bitmap secundário
  Dado uma mensagem 1804 com DE-70 (Network Mgmt Code)
  Quando o Unpacker ler o bitmap primário
  Então o Bit 1 deve estar ativo
  E deve ler 16 caracteres adicionais de bitmap
  E o DE-70 deve ser processado corretamente

Cenário: Erro de buffer truncado
  Dado uma mensagem truncada com apenas 10 bytes
  Quando o Unpacker tentar processar
  Então deve disparar UnexpectedEndOfMessageException
  E a mensagem deve indicar a posição do cursor
  E o campo que estava sendo processado

Cenário: Prefixo de comprimento excede o máximo
  Dado uma mensagem onde o prefixo LLVAR indica 99
  Mas a definição do campo permite máximo 19
  Quando o Unpacker processar o campo
  Então deve disparar InvalidLengthPrefixException
  E informar o comprimento lido versus o máximo permitido

Cenário: Parsing BER-TLV do DE-55 com length multi-byte
  Dado dados EMV com length byte 0x81 seguido de 0x20
  Quando o BerTlvParser processar
  Então deve interpretar o comprimento como 32
  E ler 32 bytes de dados

Cenário: Roundtrip unpack → pack → unpack
  Dado uma mensagem ISO 8583 válida e completa
  Quando deserializar com o Unpacker
  E serializar novamente com o Packer
  E deserializar uma segunda vez
  Então o resultado final deve ser idêntico ao primeiro

Cenário: Thread-safety do packager
  Dado um único packager imutável compartilhado
  Quando 100 threads executarem pack e unpack concorrentemente
  Então todas as mensagens devem ser serializadas corretamente
  E nenhum estado deve vazar entre threads
```

## 13. Plano de Entrega

**Fatias (ordem de implementação, herdada de BIF-000):**

1. Interfaces core e estrutura do projeto (`IsoMessage`, `Packager`, exceptions).
2. Tipos primitivos e `IsoFormatter` (STORY-001).
3. `IsoBitmap` + `IsoBitmapParser` (STORY-002).
4. `DataElementRegistry` + sub-parsers de campos compostos (STORY-003).
5. `MessageTypeIndicator` (STORY-004).
6. `IsoPacker` (STORY-005).
7. `IsoUnpacker` + `IsoCursor` (STORY-006), incluindo modos STRICT/LENIENT.
8. Benchmark JMH e suíte de roundtrip.

- **DoR:** API pública revisada (builder/fluente); regras de padding, encoding e prefixos documentadas; estratégia de exceptions tipadas aprovada; SPEC-002 entregue.
- **DoD:** cobertura > 95%; roundtrip pack↔unpack verde para mensagens `1200` e `1804` de referência; benchmark comprovando P99 < 5ms; teste de concorrência sem falhas; Javadoc/README "Getting Started" publicados; zero dependências pesadas no POM.

## 14. Referências

**Fontes legadas transformadas:**

- [`v1/Bifrost/docs/stories/BIF-000/BIF-000.md`](../../v1/Bifrost/docs/stories/BIF-000/BIF-000.md) — épico e regras RULE-001..005
- [`v1/Bifrost/docs/stories/BIF-000/STORY-001.md`](../../v1/Bifrost/docs/stories/BIF-000/STORY-001.md) — tipos primitivos e formatação
- [`v1/Bifrost/docs/stories/BIF-000/STORY-002.md`](../../v1/Bifrost/docs/stories/BIF-000/STORY-002.md) — engine de bitmaps
- [`v1/Bifrost/docs/stories/BIF-000/STORY-003.md`](../../v1/Bifrost/docs/stories/BIF-000/STORY-003.md) — dicionário de data elements
- [`v1/Bifrost/docs/stories/BIF-000/STORY-004.md`](../../v1/Bifrost/docs/stories/BIF-000/STORY-004.md) — processador de MTI
- [`v1/Bifrost/docs/stories/BIF-000/STORY-005.md`](../../v1/Bifrost/docs/stories/BIF-000/STORY-005.md) — packer/serializador
- [`v1/Bifrost/docs/stories/BIF-000/STORY-006.md`](../../v1/Bifrost/docs/stories/BIF-000/STORY-006.md) — unpacker/parser

**Documentos v2 relacionados:**

- [`v2/services/huginn.md`](../../v2/services/huginn.md) — §3.7 (mapeamento REST ↔ ISO 8583 via b8583), §3.9 (spans de serialização)
- [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md) — padrões não-funcionais herdados

**Referências normativas:**

- [`v3/referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md`](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md)
