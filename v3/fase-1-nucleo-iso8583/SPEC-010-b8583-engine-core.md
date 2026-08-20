---
id: SPEC-010
title: "b8583 — Engine Core de Parsing/Packing ISO 8583"
phase: 1
services: [b8583]
depends_on: [SPEC-002]
status: ready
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
- **Exceptions tipadas com nome do campo** e contexto (posição do cursor, bit em processamento, dados brutos): `InvalidMTIException`, `InvalidBitmapException`, `InvalidFieldValueException`, `FieldOverflowException`, `InvalidLengthPrefixException`, `UnexpectedEndOfMessageException`, `UnknownFieldException`, `MissingMtiException`, `DuplicateFieldException`, `FieldNotDefinedException`.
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

**API pública (Java 21 — pacote `com.bifrost.b8583`):**

```java
// ── Tipos e enums fundamentais ────────────────────────────────────────────────
public enum IsoFieldType { A, N, S, AN, AS, NS, ANS, B, Z, XN }   // RULE-004

public enum LengthType {
    FIXED, LVAR, LLVAR, LLLVAR, LLLLVAR;
    public int prefixDigits();     // 0, 1, 2, 3, 4
    public int maxValue();         // ilimitado(=maxLength), 9, 99, 999, 9999
}

public enum Encoding { ASCII, EBCDIC, BCD, BINARY }               // RULE-001
public enum ValidationMode { STRICT, LENIENT }

// ── Dicionário de Data Elements (imutável após build — RULE-005) ─────────────
public record DataElementDef(int bitNumber, String name, IsoFieldType format,
        int maxLength, LengthType lengthType, Encoding encoding,
        String description, SubElementParser subElementParser) {
    public boolean hasSubElements();                              // subElementParser != null
}

public sealed interface SubElementParser
        permits PositionalParser, TlvParser, BerTlvParser, BitmappedParser {
    Map<String, String> parse(byte[] data);
    byte[] pack(Map<String, String> subFields);
}
public record PositionalParser(List<SubFieldDef> subFields) implements SubElementParser {}  // DE-43, DE-54
public record TlvParser(int tagLength, int lengthDigits,
        Map<String, SubFieldDef> tagDefs) implements SubElementParser {}                    // DE-48
public record BerTlvParser(Map<String, EmvTagDef> emvTags) implements SubElementParser {}   // DE-55
public record BitmappedParser(int bitmapSize,
        DataElementRegistry subRegistry) implements SubElementParser {}                     // DE-127

public final class DataElementRegistry {                          // imutável, thread-safe
    public DataElementDef getDefinition(int bitNumber);           // FieldNotDefinedException
    public boolean hasDefinition(int bitNumber);
    public List<DataElementDef> getAllDefinitions();              // ordem crescente de bit
    public String getDialectName();
}

public final class RegistryBuilder {                              // API fluente (RULE-002)
    public static RegistryBuilder create(String dialectName);
    public RegistryBuilder extend(DataElementRegistry base);      // herança + override por bit
    public FieldBuilder field(int bit, String name);              // DuplicateFieldException no build
    public DataElementRegistry build();
    // FieldBuilder: .format(IsoFieldType) .maxLength(int) .lengthType(LengthType)
    //               .encoding(Encoding) .description(String) .subParser(SubElementParser) .add()
}

// ── MTI ──────────────────────────────────────────────────────────────────────
public record MessageTypeIndicator(MtiVersion version, MtiClass clazz,
        MtiFunction function, MtiOrigin origin) {
    public static MessageTypeIndicator parse(String mti);         // InvalidMTIException
    public String toMtiString();
    public boolean isRequest();  public boolean isResponse();
    public boolean isAdvice();   public boolean isReversal();
    public MessageTypeIndicator toResponse();                     // 1200→1210, 1420→1430, 1804→1814
}
public enum MtiVersion { ISO_1987, ISO_1993, ISO_2021 }
// MtiClass { AUTHORIZATION, FINANCIAL, FILE_ACTION, REVERSAL, RECONCILIATION,
//            ADMINISTRATIVE, FEE_COLLECTION, NETWORK_MANAGEMENT }
// MtiFunction { REQUEST, REQUEST_RESPONSE, ADVICE, ADVICE_RESPONSE, NOTIFICATION, ... }
// MtiOrigin { ACQUIRER, ACQUIRER_REPEAT, ISSUER, ISSUER_REPEAT, OTHER }

// ── Mensagem ─────────────────────────────────────────────────────────────────
public final class IsoMessage {                    // mutável apenas durante construção
    public String mti();
    public String getField(int bit);               // null se ausente
    public boolean hasField(int bit);
    public void setField(int bit, String value);   // valida contra registry (RULE-004)
    public void removeField(int bit);
    public Map<String, String> getSubFields(int bit); // exige subParser; FieldNotDefinedException
    public Map<Integer, String> fields();          // visão imutável (Map.copyOf)
}

// ── Packager: registry + encodings por componente — imutável, compartilhável ─
public interface Packager {
    String dialectName();
    DataElementRegistry registry();
    Encoding mtiEncoding();          // MTI: 4 bytes ASCII ou 2 bytes BCD
    Encoding bitmapEncoding();       // bitmap: 16/32 hex chars ou 8/16 bytes raw
    Encoding lengthPrefixEncoding(); // prefixo LLVAR/LLLVAR em ASCII ou BCD
    IsoPacker packer();
    IsoUnpacker unpacker();
    static Packager of(DataElementRegistry reg, Encoding mti, Encoding bitmap, Encoding prefix);
}

public final class IsoPacker {                     // thread-safe, sem estado mutável
    public byte[] pack(String mti, Map<Integer, String> fields);
    public byte[] pack(IsoMessage message);
}
public final class IsoUnpacker {
    public IsoMessage unpack(byte[] raw);                          // ValidationMode.STRICT
    public IsoMessage unpack(byte[] raw, ValidationMode mode);
}
public final class IsoCursor {                     // navegação explícita do buffer
    public byte[] read(int n);  public byte[] peek(int n);
    public int position();      public int remaining();
    public boolean hasRemaining(int n);
    public void ensureRemaining(int n);            // UnexpectedEndOfMessageException
}

// ── Exceptions (todas carregam bit e posição quando aplicável) ───────────────
public abstract sealed class IsoException extends RuntimeException
        permits InvalidMTIException, InvalidBitmapException, InvalidFieldValueException,
                FieldOverflowException, InvalidLengthPrefixException,
                UnexpectedEndOfMessageException, UnknownFieldException,
                MissingMtiException, DuplicateFieldException, FieldNotDefinedException {
    public OptionalInt bit();        // bit em processamento, se houver
    public OptionalInt position();   // posição do cursor no buffer, se houver
}

// ── Hooks de instrumentação (conectados pelo Huginn — seção 11) ──────────────
public interface IsoMetricsListener {
    void onPack(Duration elapsed);
    void onUnpack(Duration elapsed);
    void onError(Class<? extends IsoException> type, int bit);
}
```

**Exemplo de uso — pack e unpack de mensagem realista (vetor canônico da STORY-005):**

```java
// 1. Construção (uma vez, no startup) — packager imutável compartilhado (RULE-005)
DataElementRegistry base = RegistryBuilder.create("iso1993-base")
    .field(2, "PAN").format(IsoFieldType.N).maxLength(19)
        .lengthType(LengthType.LLVAR).encoding(Encoding.ASCII).add()
    .field(3, "Processing Code").format(IsoFieldType.N).maxLength(6)
        .lengthType(LengthType.FIXED).encoding(Encoding.ASCII).add()
    // ... demais bits 4..128 (o registry base completo é empacotado na lib)
    .build();
Packager packager = Packager.of(base, Encoding.ASCII, Encoding.ASCII, Encoding.ASCII);

// 2. Pack — mensagem financeira 1200 (resultado: 119 bytes, ver seção "Exemplo canônico")
byte[] wire = packager.packer().pack("1200", Map.ofEntries(
    Map.entry(2,  "4111111111111111"), Map.entry(3,  "003000"),
    Map.entry(4,  "000000015050"),     Map.entry(7,  "0212073000"),
    Map.entry(11, "123456"),           Map.entry(14, "2612"),
    Map.entry(22, "051"),              Map.entry(25, "00"),
    Map.entry(37, "000000123456"),     Map.entry(41, "TERM0001"),
    Map.entry(42, "000000000012345"),  Map.entry(49, "986")));
// wire = "1200" + bitmap "7224048008C08000" + "16"+"4111111111111111" + "003000" + ...

// 3. Unpack (STRICT) e leitura tipada
IsoMessage msg = packager.unpacker().unpack(wire);
assert msg.mti().equals("1200") && msg.getField(4).equals("000000015050");
assert MessageTypeIndicator.parse(msg.mti()).toResponse().toMtiString().equals("1210");

// 4. Bitmap secundário automático — 1804 com DE-70 (RULE-003)
byte[] echo = packager.packer().pack("1804", Map.of(
    7, "0212080000", 11, "000001", 48, "NETWORK TEST DATA", 70, "301"));
// bitmaps emitidos: "8220000001000000" + "0400000000000000" (Bit 1 setado automaticamente)
```

## 8. Modelo de Dados

N/A — biblioteca stateless, sem persistência própria. O registro de transações (`payment_events`) permanece no Huginn (v2 §3.6).

## 9. Requisitos Não-Funcionais

Herdar padrões de [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md). Deltas específicos:

| Requisito | Alvo | Verificação |
| :-- | :-- | :-- |
| Latência pack/unpack (mensagem completa) | **P50 < 0,5ms; P99 < 5ms** (contribui para o span `huginn.serialize`/`huginn.deserialize` do budget de 200ms do authorize) | Benchmark JMH com a mensagem 1200 de referência (119 bytes), 1 core, no CI |
| Throughput | **≥ 50.000 msg/s por core** (pack ou unpack da mensagem 1200 de referência) | JMH throughput mode |
| Thread-safety | Packagers imutáveis; pack/unpack concorrentes sem lock global; teste com 100 threads sem falha | Teste de concorrência + jcstress opcional |
| Cobertura de testes | **> 95% de linha, > 90% de branch** (biblioteca core — acima do padrão global) | JaCoCo gate no CI |
| Dependências | Zero frameworks pesados; apenas JDK 21 (JMH e JUnit somente em `test`) | Análise do POM no CI |
| Alocação | **< 2KB alocados por operação** no hot path (buffer pré-dimensionado, sem alocação por campo) | JMH GC profiler (`-prof gc`) |
| Memória residente | **< 1MB por packager** carregado (registry de 128 DEs + sub-parsers) | Teste de footprint |
| Inicialização | Registry base (128 DEs) construído em **< 50ms** | Teste de startup |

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

Cenário: Encoding incompatível detectado no unpack
  Dado um packager com DE-3 configurado como BCD (3 bytes)
  E uma mensagem cujo DE-3 chega em ASCII (6 bytes "303030303030")
  Quando o Unpacker processar em modo STRICT
  Então deve lançar InvalidFieldValueException (nibble inválido para BCD)
  E o contexto deve citar o bit 3, a posição do cursor e o encoding esperado

Cenário: Bitmap inconsistente com o conteúdo da mensagem
  Dado um bitmap primário com o Bit 1 (Continuation) ativo
  E a mensagem terminando antes do bitmap secundário completo
  Quando o Unpacker processar
  Então deve lançar InvalidBitmapException
  E informar quantos bytes de bitmap secundário eram esperados versus lidos

Cenário: Bit ativo sem dados correspondentes
  Dado um bitmap indicando o DE-49 presente
  E a mensagem terminando antes do início do DE-49
  Quando o Unpacker processar
  Então deve lançar UnexpectedEndOfMessageException
  E o contexto deve indicar "Field 49" e a posição do cursor

Cenário: Modo LENIENT prossegue com warning
  Dado uma mensagem com DE-3 contendo caractere inválido para o tipo n
  Quando o Unpacker processar em modo LENIENT
  Então nenhuma exceção deve ser lançada
  E o campo deve ser exposto com o valor bruto lido
  E um warning estruturado deve ser reportado via IsoMetricsListener

Cenário: Performance de pack/unpack sob benchmark
  Dado o benchmark JMH com a mensagem 1200 de referência (119 bytes)
  Quando executar pack e unpack continuamente em um único core
  Então o P99 deve ser inferior a 5ms e o P50 inferior a 0,5ms
  E o throughput deve ser de no mínimo 50.000 mensagens/segundo por core
  E a alocação média deve ser inferior a 2KB por operação
```

## 13. Plano de Entrega

**Fatias nomeadas (ordem de implementação, herdada de BIF-000; tamanho: P ≈ ≤2 dias, M ≈ 3–5 dias, G ≈ 1–2 semanas):**

| Fatia | Conteúdo | Tam. | DoR (verificável) | DoD (verificável) |
| :-- | :-- | :-- | :-- | :-- |
| **S1** | Interfaces core e estrutura do projeto: `IsoMessage`, `Packager`, enums, hierarquia `IsoException` | P | SPEC-002 entregue (repo/CI); API da seção 7 revisada pelo time do Huginn | Projeto compila no CI; Javadoc das interfaces públicas; POM sem dependências pesadas |
| **S2** | Tipos primitivos + `IsoFormatter` (padding, charset, encodings ASCII/EBCDIC/BCD/binário) — STORY-001 | M | S1 mergeada; tabela de padding/encoding da seção 3 aprovada | Todos os cenários de formatação da seção 12 verdes; cobertura da camada > 95% |
| **S3** | `IsoBitmap` + `IsoBitmapParser` (MSB-first, auto Bit 1, hex ↔ bytes, extensível a terciário) — STORY-002 | M | S1 mergeada | Cenários de bitmap (auto-set/auto-clear/rejeição de Bit 1 manual) verdes |
| **S4** | `DataElementRegistry` + `RegistryBuilder` + sub-parsers (Positional/Tlv/BerTlv/Bitmapped) com os 128 DEs base — STORY-003 | G | S2 mergeada; Annex C disponível como referência do dicionário | Consulta dos 128 DEs testada; 4 sub-parsers com testes dedicados (DE-43, DE-48, DE-54, DE-55, DE-127); `DuplicateFieldException` coberta |
| **S5** | `MessageTypeIndicator` + enums de MTI e matching request↔response — STORY-004 | P | S1 mergeada | Matching `x200→x210`, `x420→x430`, `x800→x810` testado; `InvalidMTIException` coberta |
| **S6** | `IsoPacker` (ordem canônica, prefixos ASCII/BCD, buffer pré-dimensionado) — STORY-005 | M | S2–S5 mergeadas | Vetores canônicos 1200 (119 bytes) e 1804 (75 bytes) byte a byte; exceptions de pack cobertas |
| **S7** | `IsoUnpacker` + `IsoCursor` + modos STRICT/LENIENT — STORY-006 | G | S6 mergeada | Cenários de erro (truncada, prefixo inválido, bitmap inconsistente, encoding errado) verdes; LENIENT reporta warning via hook |
| **S8** | Benchmark JMH, suíte de roundtrip e teste de concorrência (100 threads) | M | S7 mergeada; targets de RNF da seção 9 acordados | JMH no CI comprovando P50/P99/throughput/alocação da seção 9; roundtrip e concorrência verdes; README "Getting Started" publicado |

- **DoR da spec (atendido):** API pública definida na seção 7 (builder fluente, records, sealed interfaces); regras de padding, encoding e prefixos especificadas na seção 3; estratégia de exceptions tipadas definida (hierarquia sealed com contexto bit/posição); depende apenas de SPEC-002 entregue para iniciar S1.
- **DoD da spec:** cobertura > 95% linha / > 90% branch; roundtrip pack↔unpack verde para as mensagens `1200` e `1804` de referência; benchmark JMH comprovando os alvos da seção 9; teste de concorrência sem falhas; Javadoc/README "Getting Started" publicados; zero dependências pesadas no POM.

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
