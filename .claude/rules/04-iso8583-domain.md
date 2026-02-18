# Regra 04 — Domínio ISO 8583 (Contexto Simulador)

> Esta regra descreve o domínio ISO 8583 no contexto do simulador de autorizador.
> O simulador usa a biblioteca `com.bifrost:b8583` para parsing e packing de mensagens.
> O simulador implementa o PAPEL DE AUTORIZADOR (recebe requests, retorna responses).

## Papel do Simulador
- **Recebe:** Mensagens ISO 8583 de request (1100, 1200, 1420, 1804)
- **Retorna:** Mensagens ISO 8583 de response (1110, 1210, 1430, 1814)
- **Decide:** Response Code (DE-39) baseado em regras configuráveis
- **Persiste:** Todas as transações no PostgreSQL para auditoria

## Suporte Multi-Versão ISO 8583 (OBRIGATÓRIO)

O simulador DEVE suportar as **3 versões** do padrão ISO 8583:

| Versão | Ano | MTI | LLLLVAR | Notas |
|--------|-----|-----|---------|-------|
| ISO 8583:1987 | 1987 | 4 dígitos (VFCO) | ❌ Não existe | Versão original |
| ISO 8583:1993 | 1993 | 4 dígitos (VFCO) | ❌ Não existe | Versão mais usada no Brasil |
| ISO 8583:2021 | 2021 | 3 dígitos (FCO) | ✅ Suportado | Versão moderna |

### Detecção de Versão
- A versão é determinada pelo **Dialeto** configurado no b8583
- Cada conexão TCP pode usar um dialeto diferente
- O simulador detecta a versão pelo MTI recebido:
  - 4 dígitos → 1987 ou 1993
  - 3 dígitos → 2021

### Diferenças Críticas entre Versões
| Aspecto | 1987/1993 | 2021 |
|---------|-----------|------|
| MTI | 4 dígitos (0200, 0210) | 3 dígitos (200, 210) |
| Length prefix | LVAR, LLVAR, LLLVAR | + LLLLVAR |
| DE-48 | LLLVAR (max 999) | LLLLVAR (max 9999) |
| Composite fields | Básico | Expandido (4.4.3) |
| Annex J corrections | Aplicáveis | Nativo |

### Configuração de Versão
```properties
# application.properties
simulator.iso.default-version=1993
simulator.iso.supported-versions=1987,1993,2021
simulator.iso.dialect.default=base-1993
```

### Impacto na Lib b8583
- A lib b8583 já suporta multi-versão via `IsoVersion` enum
- O simulador configura o `IsoDialect` com a versão adequada
- Flag `applyAnnexJ` controla compatibilidade retroativa

## Regras Transversais (EPIC-001)
### RULE-001: Regra de Centavos
Os centavos do valor da transação (DE-4) determinam o Response Code:
| Centavos | RC | Descrição |
|----------|-----|-----------|
| .00 a .50 | 00 | Aprovado |
| .51 | 51 | Saldo insuficiente |
| .05 | 05 | Erro genérico |
| .14 | 14 | Cartão inválido |
| .43 | 43 | Cartão roubado |
| .57 | 57 | Transação não permitida |
| .96 | 96 | Erro no sistema |

### RULE-002: Regra de Timeout
Se o TID/MID possui flag de timeout, o simulador aguarda 35 segundos antes de responder.

# Regras de Dominio ISO 8583

## Estrutura de uma Mensagem ISO 8583

```
[Header (opcional)] [MTI 4 bytes] [Primary Bitmap 16 hex] [Secondary Bitmap 16 hex se Bit 1 set] [Fields em ordem crescente de bit]
```

## MTI (Message Type Indicator)

- Versoes 1987/1993: 4 digitos (ex: `0200`, `0210`, `0800`)
- Versao 2021: 3 digitos (ex: `200`, `210`, `800`)
- Composicao: Version + Class + Function + Origin
- Matching: request `x200` ↔ response `x210` (funcao +10)

## Bitmaps

- Primary Bitmap: bits 1-64 (16 hex chars ou 8 bytes)
- Secondary Bitmap: bits 65-128 (presente apenas se Bit 1 esta setado)
- **Bit 1 e gerenciado AUTOMATICAMENTE** pela biblioteca
  - Se qualquer bit 65-128 esta set → Bit 1 deve ser set
  - Se nenhum bit 65-128 esta set → Bit 1 deve estar unset
- Bit 0 e INVALIDO (nunca usar)
- Range valido: bits 2 a 128

## Tipos de Campo ISO

```
a      — alfabetico (A-Z, a-z, espaco)
n      — numerico (0-9)
s      — caracteres especiais
an     — alfanumerico
as     — alfabetico + especiais
ns     — numerico + especiais
ans    — alfanumerico + especiais
anp    — alfanumerico + padding
ansb   — alfanumerico + especiais + binario
b      — binario (raw bytes)
z      — track 2 (0-9, =, D, F)
x+n    — sinal (C/D) + numerico
xn     — sinal no prefixo + numerico
```

## Padding e Alinhamento

- Tipos numericos (`n`, `x+n`, `xn`): RIGHT-justified, zero-padded a esquerda
- Tipos alfanumericos (`a`, `an`, `ans`, etc.): LEFT-justified, space-padded a direita
- Tipo binario (`b`): sem padding, tamanho exato
- Tipo track (`z`): right-padded com `F`

## Tipos de Comprimento

```
FIXED   — tamanho fixo, sem prefixo
LVAR    — 1 digito de prefixo, max 9
LLVAR   — 2 digitos de prefixo, max 99
LLLVAR  — 3 digitos de prefixo, max 999
LLLLVAR — 4 digitos de prefixo, max 9999 (somente versao 2021)
```

## Encodings

Tres eixos independentes de encoding:
1. **MTI encoding**: como o MTI e representado no wire (ASCII, BCD, EBCDIC)
2. **Bitmap encoding**: como o bitmap e representado (HEX string, binary raw)
3. **Field encoding**: como os campos sao representados (ASCII, BCD, EBCDIC)

Cada eixo e configuravel independentemente por dialeto.

## Multi-Versao (Annex J)

A biblioteca deve suportar ISO 8583 versoes 1987, 1993 e 2021:
- Usar bit re-assignments recomendados para campos reservados
- Adotar tipo Composite (4.4.3) mesmo em versoes antigas
- Expandir LLLVAR → LLLLVAR onde recomendado (bits 55/56/110/111/112/115)
- Flag `applyAnnexJ` no dialeto controla se correcoes do Annex J sao aplicadas

## Dialetos

- Dialeto = Registry + IsoVersion + Encoding Config + applyAnnexJ flag
- Suporte a heranca: Base ISO → Visa/Mastercard/Cielo/Rede
- Dialetos sao IMUTAVEIS apos construcao (ADR-005)

## Headers de Mensagem

Plugaveis via sealed interface `MessageHeader`:
- `NoHeader` — padrao, sem header
- `LengthPrefixHeader` — prefixo de tamanho 2 ou 4 bytes
- `TpduHeader` — header TPDU 5 bytes
- `IsoProtocolHeader` — header ASCII variavel
- `FixedLengthHeader` — header opaco tamanho fixo

## Dados Sensiveis — NUNCA Logar

- PAN completo (campo 2) — mascarar com `****`
- PIN Block (campo 52) — NUNCA logar, nem em TRACE
- CVV/CVC — NUNCA logar
- Track Data (campos 35, 36) — mascarar parcialmente

## Campos Importantes (Referencia Rapida)

```
DE-2:   PAN (Primary Account Number) — LLVAR n..19
DE-3:   Processing Code — n 6
DE-4:   Amount, Transaction — n 12
DE-7:   Transmission Date/Time — n 10
DE-11:  STAN (Systems Trace Audit Number) — n 6
DE-12:  Local Transaction Time — n 6
DE-14:  Date, Expiration — n 4 (YYMM)
DE-25:  Point of Service Condition Code — n 2
DE-35:  Track 2 Data — LLVAR z..37
DE-37:  Retrieval Reference Number — an 12
DE-38:  Authorization Identification Response — an 6
DE-39:  Response Code — an 2
DE-41:  Card Acceptor Terminal ID — ans 8
DE-42:  Card Acceptor ID Code — ans 15
DE-43:  Card Acceptor Name/Location — ans 40 (composite)
DE-48:  Additional Data — LLLVAR ans..999
DE-52:  PIN Data — b 8 (NUNCA LOGAR)
DE-55:  ICC System Related Data — LLLVAR b..999 (EMV TLV)
```
