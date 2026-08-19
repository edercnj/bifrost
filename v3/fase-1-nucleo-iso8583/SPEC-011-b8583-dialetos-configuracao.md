---
id: SPEC-011
title: "b8583 — Dialetos Configuráveis, MTI Multi-Versão e Utilitários"
phase: 1
services: [b8583]
depends_on: [SPEC-010]
status: proposed
sources:
  - v1/Bifrost/docs/stories/BIF-000/BIF-000.md
  - v1/Bifrost/docs/stories/BIF-000/STORY-006.md
  - v3/referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md
v2_refs:
  - v2/services/huginn.md
---

# SPEC-011 — b8583 — Dialetos Configuráveis, MTI Multi-Versão e Utilitários

## 1. Objetivo

Estender o engine core da b8583 (SPEC-010) com a camada de **dialetos configuráveis**: carregamento de definições de layout via JSON, XML ou código (RULE-002), suporte simultâneo às três versões de MTI (1987 `0xxx`, 1993 `1xxx`, 2021 `xxx`) com o mapeamento X-notation do v2, dicionário de Data Elements alinhado ao Annex C da ISO 8583:2021 e utilitários de debug (ISO Dump / Hex Dump) com mascaramento PCI-DSS. Com esta entrega, o Huginn passa a configurar a versão ISO e o layout de campos **por adquirente**, sem recompilar a lib.

## 2. Valor de Negócio

- **Problema:** cada adquirente (Cielo, Rede, Stone...) fala uma variante própria de ISO 8583 — versões de MTI diferentes, tamanhos e formatos de campo distintos. Hardcodar um único layout obrigaria um fork da engine por adquirente e inviabilizaria o roteamento multi-adquirente do Huginn.
- **Beneficiários:** desenvolvedores de conectores (novo dialeto = novo arquivo de configuração, não novo código); operação/SRE (dumps mascarados aceleram troubleshooting sem expor PAN); segurança (mascaramento nativo elimina vazamento acidental em logs).
- **Métrica de sucesso:** um novo dialeto simples é declarado apenas em JSON/XML e passa nos testes de conformidade; a mesma transação lógica serializa corretamente como `0200`, `1200` e `200` apenas trocando a configuração de versão; nenhum PAN íntegro aparece em qualquer saída de dump.

## 3. Escopo

- **Carregamento de definições de dialeto** por três estratégias (RULE-02 / STORY-003 §3.4):
  - *Code-first:* API fluente `RegistryBuilder` (já existente na SPEC-010), com herança (`extend(base)`) e override por campo.
  - *JSON Config:* schema próprio da b8583 (bit, name, format, maxLength, lengthType, encoding, subparser).
  - *XML Config:* formato compatível com o ecossistema jPOS/GenericPackager, para migração de definições existentes de mercado.
- **Packagers imutáveis e compartilháveis:** o resultado do carregamento é um `Packager` imutável (thread-safe), cacheável em mapa `dialeto → Packager` por processo; recarga gera nova instância (nunca mutação in-place).
- **Validação no carregamento:** bit duplicado (`DuplicateFieldException`), formato desconhecido, `maxLength` incompatível com `lengthType` — falha rápida na inicialização, nunca em runtime transacional.
- **Suporte às três versões de MTI** com a convenção X-notation do v2 (Huginn §2.1): a versão é atributo do dialeto; a API de negócio usa MTI genérico (`X200`) e o dialeto resolve o MTI concreto no pack/unpack.
- **Dicionário de DEs baseado no Annex C:** o registry base ISO é revisado contra a [tabela C.1](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md) (data elements e sub-elements em ordem de bit), citada como referência normativa — sem reprodução integral na lib.
- **Dialeto base "ISO 8583:1993 puro"** empacotado como referência de conformidade e ponto de partida de herança para dialetos de adquirentes.
- **ISO Dump / Hex Dump para debug** (STORY-007 do épico BIF-000): representação legível campo-a-campo (bit, nome, tipo, valor) e dump hexadecimal com offset, ambos com **mascaramento obrigatório** de dados sensíveis.

## 4. Fora de Escopo

- Dialeto Cielo completo (subcampos proprietários, matriz por fluxo, golden files) → **SPEC-012**.
- Distribuição/versionamento remoto de configurações de dialeto (a lib apenas carrega de classpath/arquivo/string; a gestão de artefatos é do consumidor).
- Assinatura de configurações (padrão Svalinn aplica-se a routing rules do Huginn, não ao layout ISO embarcado).
- Novos tipos primitivos ou parsers de campo composto — fornecidos pela SPEC-010.

## 5. Dependências

| Tipo | Dependência | Motivo |
| :-- | :-- | :-- |
| Spec | SPEC-010 | Engine core (registry, packer, unpacker, tipos, exceptions) é a base estendida |
| Serviço/Infra v2 | [Huginn](../../v2/services/huginn.md) §2.1/§3.7 | Contrato de versão ISO configurável por adquirente via Dialects |
| Norma | [Annex C — ISO 8583:2021](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md) | Fonte normativa do dicionário de DEs |

## 6. Arquitetura e Design

```mermaid
flowchart TD
    JSON["dialeto.json"] --> Loader["DialectLoader"]
    XML["dialeto.xml (compat jPOS)"] --> Loader
    Code["RegistryBuilder (code-first)"] --> Packager
    Loader --> Validate{"Validação de definições"}
    Validate -- erro --> Fail["DialectConfigurationException (fail-fast)"]
    Validate -- ok --> Packager["Packager imutável"]
    Base["Dialeto base ISO 8583:1993 puro"] -. herança .-> Packager
    Packager --> Engine["IsoPacker / IsoUnpacker (SPEC-010)"]
    Engine --> Dump["IsoDump / HexDump (mascarado)"]
```

**Decisões de design:**

1. **Herança de dialetos:** `ISO8583 Base → Visa / Mastercard / Cielo / Rede` — um dialeto declara apenas os overrides; campos não sobrescritos vêm do base (STORY-003 §3.4).
2. **Versão de MTI como atributo do dialeto:** cada dialeto declara `mtiVersion: ISO_1987 | ISO_1993 | ISO_2021`. O `MessageTypeIndicator` (SPEC-010) ganha conversão entre versões preservando classe/função/origem — `X200` no dialeto 1987 emite `0200`, no 1993 emite `1200`, no 2021 emite `200` (3 dígitos, sem dígito de versão).
3. **Imutabilidade:** `DialectLoader` produz packagers imutáveis; consumidores mantêm um mapa `acquirer → Packager` compartilhado entre threads (alinhado ao pool por adquirente do Huginn).
4. **Dump como visitor:** `IsoDump` percorre a `IsoMessage` consultando o registry; a política de mascaramento é aplicada **antes** de qualquer formatação de saída — não existe API de dump sem mascaramento.

**Tabela de MTIs por versão ISO (X-notation, herdada do Huginn §2.1):**

| MTI Genérico | ISO 1987 (0xxx) | ISO 1993 (1xxx) | ISO 2021 (xxx) | Descrição |
| :--- | :--- | :--- | :--- | :--- |
| X200 | 0200 | 1200 | 200 | Financial Transaction Request |
| X210 | 0210 | 1210 | 210 | Financial Transaction Response |
| X202 | 0202 | 1202 | 202 | Financial Transaction Advice (confirmação) |
| X220 | 0220 | 1220 | 220 | Financial Transaction Advice (acquirer) |
| X400 | 0400 | 1400 | 400 | Reversal Request |
| X410 | 0410 | 1410 | 410 | Reversal Response |
| X420 | 0420 | 1420 | 420 | Reversal Advice |
| X430 | 0430 | 1430 | 430 | Reversal Advice Response |
| X800 | 0800 | 1800 | 800 | Network Management Request (echo test) |
| X810 | 0810 | 1810 | 810 | Network Management Response |

## 7. Contratos

- **REST:** N/A — biblioteca embarcada.
- **Eventos Kafka:** N/A.
- **ISO 8583:** MTIs conforme tabela X-notation acima; dicionário de DEs conforme [`Annex C`](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md) (referência do registry base — inclusive campos compostos com sub-elements, ex.: DE-3 com transaction type + account types, DE-4 com currency + minor unit + value na representação 2021).

**Schema JSON de dialeto (contrato de configuração):**

```json
{
  "dialect": "iso1993-base",
  "extends": null,
  "mtiVersion": "ISO_1993",
  "mtiEncoding": "ASCII",
  "bitmapEncoding": "ASCII_HEX",
  "fields": [
    { "bit": 2,  "name": "PAN",             "format": "n",   "maxLength": 19,  "lengthType": "LLVAR",  "encoding": "ASCII" },
    { "bit": 3,  "name": "Processing Code", "format": "n",   "maxLength": 6,   "lengthType": "FIXED",  "encoding": "ASCII" },
    { "bit": 55, "name": "ICC Data",        "format": "b",   "maxLength": 999, "lengthType": "LLLVAR", "encoding": "BINARY", "subParser": "BER_TLV" }
  ]
}
```

**API pública adicionada:**

```java
Packager DialectLoader.fromJson(InputStream cfg);
Packager DialectLoader.fromXml(InputStream cfg);      // compat jPOS/GenericPackager
Packager DialectLoader.baseIso1993();                  // dialeto de referência
String IsoDump.dump(IsoMessage msg);                   // sempre mascarado
String HexDump.dump(byte[] raw, MaskProfile profile);  // offsets + hex + ASCII mascarado
```

## 8. Modelo de Dados

N/A — configurações de dialeto são artefatos estáticos (classpath/arquivo); não há persistência em banco.

## 9. Requisitos Não-Funcionais

Herdar [`v2/02-padroes-globais.md`](../../v2/02-padroes-globais.md). Deltas:

| Requisito | Alvo |
| :-- | :-- |
| Carga de dialeto (JSON/XML) | < 100ms por dialeto, apenas na inicialização (fora do hot path) |
| Pack/unpack com dialeto configurado | Mantém P99 < 5ms da SPEC-010 (resolução de dialeto é lookup O(1)) |
| Thread-safety | Packagers carregados são imutáveis; troca de configuração = nova instância |
| Cobertura de testes | > 95% (padrão da lib) |
| Dump | Nunca no hot path transacional; uso sob demanda (debug/nível TRACE do consumidor) |

## 10. Segurança

- **Mascaramento PCI-DSS obrigatório nos dumps:** DE-2 (PAN) exibido como `411111******1111` (6 primeiros + 4 últimos); DE-35/DE-45 (Track 2/Track 1) e DE-52 (PIN block) exibidos como `***MASKED***`; DE-55 exibe apenas tags e comprimentos, nunca valores de tags sensíveis. A política é declarável por dialeto (`MaskProfile`), com o perfil default cobrindo PAN/track/PIN — não existe caminho de API que produza dump sem máscara.
- **Fail-fast de configuração:** dialeto malformado impede a inicialização do consumidor (nunca degrada silenciosamente para o dialeto base).
- **Superfície de parsing de configuração:** JSON/XML de dialeto vem do classpath do consumidor (artefato versionado), não de entrada externa em runtime; ainda assim o loader valida limites (bit 2–128, maxLength ≤ 9999) — mitigação alinhada à SPEC-004.

## 11. Observabilidade

- Hook de inicialização reporta ao consumidor: dialetos carregados, versão de MTI e hash da configuração — o Huginn loga isso no startup do conector por adquirente.
- Contador (via hooks da SPEC-010) de erros de pack/unpack **por dialeto**, permitindo ao Huginn expor `huginn_iso_errors_total{acquirer, dialect}`.
- Dump mascarado é a ferramenta oficial de troubleshooting de mensagens em produção (logs TRACE sob demanda).

## 12. Critérios de Aceite

```gherkin
Cenário: Construção de dialeto via Builder com herança
  Dado um RegistryBuilder com base ISO 8583
  Quando eu sobrescrever o campo 48 para LLLLVAR
  E construir o dialeto
  Então o dialeto deve ter o campo 48 como LLLLVAR
  E os demais campos devem permanecer inalterados

Cenário: Carregamento de dialeto via JSON
  Dado um arquivo JSON com a definição dos campos 2, 3 e 55
  Quando o DialectLoader carregar a configuração
  Então o packager resultante deve conter as definições declaradas
  E os campos não declarados devem vir do dialeto base estendido

Cenário: Carregamento de dialeto via XML compatível jPOS
  Dado um arquivo XML no formato GenericPackager
  Quando o DialectLoader carregar a configuração
  Então o packager resultante deve ser equivalente ao dialeto declarado
  E deve serializar as mesmas mensagens do dialeto JSON correspondente

Cenário: Validação de conflito de definição
  Dado uma configuração de dialeto que define o mesmo bit duas vezes
  Quando o DialectLoader carregar a configuração
  Então deve lançar DuplicateFieldException
  E a mensagem deve informar o bit conflitante

Cenário: Falha rápida em configuração malformada
  Dado um JSON de dialeto com lengthType "LLVAR" e maxLength 500
  Quando o DialectLoader carregar a configuração
  Então deve lançar DialectConfigurationException na inicialização
  E nenhum packager parcial deve ficar disponível

Cenário: Packager imutável compartilhado entre threads
  Dado um dialeto carregado uma única vez
  Quando 100 threads usarem o mesmo packager para pack e unpack
  Então nenhuma condição de corrida deve ocorrer
  E o resultado deve ser idêntico ao processamento sequencial

Cenário: Resolução de MTI genérico por versão do dialeto
  Dado a operação authorize com MTI genérico X200
  Quando serializada com dialeto ISO 1987
  Então o MTI emitido deve ser "0200"
  Quando serializada com dialeto ISO 1993
  Então o MTI emitido deve ser "1200"
  Quando serializada com dialeto ISO 2021
  Então o MTI emitido deve ser "200"

Cenário: Matching de resposta preservado entre versões
  Dado o MTI "0400" recebido em dialeto ISO 1987
  Quando chamar toResponse()
  Então o MTI resultante deve ser "0410"
  E o MTI genérico correspondente deve ser X410

Cenário: Conformidade do dialeto base ISO 8583:1993 puro
  Dado o dialeto base fornecido pela biblioteca
  Quando serializar a mensagem 1200 de referência da SPEC-010
  Então o resultado byte a byte deve ser idêntico ao vetor esperado
  E o unpack do resultado deve reproduzir os campos originais

Cenário: ISO Dump com mascaramento de PAN
  Dado uma IsoMessage com DE-2 = "4111111111111111"
  Quando gerar o ISO Dump
  Então a saída deve conter "411111******1111"
  E não deve conter o PAN íntegro em nenhuma linha

Cenário: Hex Dump com mascaramento de trilha
  Dado uma mensagem bruta contendo DE-35 (Track 2)
  Quando gerar o Hex Dump com o perfil de máscara default
  Então os bytes correspondentes ao conteúdo da trilha devem aparecer mascarados
  E os offsets e demais campos devem permanecer legíveis

Cenário: Dump nunca expõe PIN block
  Dado uma IsoMessage com DE-52 preenchido
  Quando gerar qualquer formato de dump
  Então o valor do DE-52 deve aparecer como "***MASKED***"
```

## 13. Plano de Entrega

**Fatias sugeridas:**

1. `DialectLoader` JSON + validação fail-fast (reusando `RegistryBuilder`).
2. Herança de dialetos e empacotamento do dialeto base "ISO 8583:1993 puro".
3. Suporte multi-versão de MTI (X-notation, conversão entre 1987/1993/2021).
4. `DialectLoader` XML (compatibilidade jPOS/GenericPackager).
5. Revisão do registry base contra o Annex C (2021).
6. `IsoDump`/`HexDump` com `MaskProfile` e política PCI default.

- **DoR:** SPEC-010 entregue; schema JSON de dialeto revisado; lista priorizada de dialetos-alvo (base 1993, Cielo na SPEC-012); política de mascaramento aprovada pela segurança.
- **DoD:** dialeto base 1993 passa na suíte de conformidade (vetores byte a byte); a mesma transação serializa nas três versões de MTI apenas por configuração; dumps auditados sem dado sensível; cobertura > 95%; documentação de "como criar um dialeto" publicada no README da lib.

## 14. Referências

**Fontes legadas transformadas:**

- [`v1/Bifrost/docs/stories/BIF-000/BIF-000.md`](../../v1/Bifrost/docs/stories/BIF-000/BIF-000.md) — RULE-002 (definição flexível), índice STORY-006/007
- [`v1/Bifrost/docs/stories/BIF-000/STORY-006.md`](../../v1/Bifrost/docs/stories/BIF-000/STORY-006.md) — unpacker/parser e requisitos de configuração por packager/dialeto

**Documentos v2 relacionados:**

- [`v2/services/huginn.md`](../../v2/services/huginn.md) — §2.1 (X-notation e tabela de MTIs por versão), §3.7 (Dialects por adquirente)

**Referências normativas:**

- [`v3/referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md`](../referencias/iso8583/ISO_8583_2021_Annex_C_Data_Element_Definitions.md) — dicionário normativo de DEs (citado, não copiado)
