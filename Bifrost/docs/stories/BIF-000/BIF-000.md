# Épico: Biblioteca de Parsing e Montagem ISO 8583 (Engine ISO)

**Autor:** Tech Lead / Arquiteto de Software
**Data:** 11 de Fevereiro de 2026
**Versão:** 1.0
**Status:** Em Refinamento

## 1. Visão Geral

**Chave Jira:** LIB-ISO-CORE

Este épico abrange a concepção e desenvolvimento de uma biblioteca (JAR/Lib)
robusta, performática e reutilizável para o processamento de mensagens no padrão
**ISO 8583**. O objetivo é abstrair a complexidade de _parsing_ (deserialização)
e _packing_ (serialização) dos bytes brutos em objetos de negócio e vice-versa.

A biblioteca deve ser agnóstica a regras de negócio específicas (como autorizações
ou rotas), focando puramente na integridade estrutural da mensagem, validação de
tipos de dados e eficiência de processamento. Ela será o "coração" utilizado por
outros componentes, como o Simulador (BIF-001) e Gateways de Pagamento.

## 2. Anexos e Referências

- **ISO 8583:1987 / 1993 / 2003 specs** (Internal Link)
- **ISO 8583:2021 spec** (versão mais recente)
  - Annex C — Data Element Definitions
  - Annex D — Code Listings
  - Annex E — Message Class Definitions
  - Annex J — Prior Versions (interoperabilidade)
- **Documentação de Estrutura de Bitmaps**

## 3. Definições de Qualidade Globais

### Global Definition of Ready (DoR)

- Interface de uso da biblioteca definida (API Fluente ou Builder Pattern).
- Suporte a definições de campos configuráveis (via Código, JSON ou XML).
- Estrategia de tratamento de erros de _parsing_ (Exceptions tipadas).

### Global Definition of Done (DoD)

- **Cobertura:** > 95% Testes Unitários (Crítico, pois é uma biblioteca core).
- **Sem Dependências Pesadas:** A biblioteca deve evitar frameworks pesados para
  garantir leveza e fácil integração.
- **Thread-Safety:** A engine deve ser segura para uso concorrente em ambientes
  de alta volumetria.
- **Performance:** Parsing/Packing de mensagem completa < 5ms (P99).
- **Documentação:** Javadoc/README com exemplos claros de uso (Getting Started).

## 4. Requisitos e Regras de Negócio Transversais (Source of Truth)

| ID             | Título                        | Descrição                                                                                                                                                                                                                                                                                                                                                          |
| :------------- | :---------------------------- | :----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **[RULE-001]** | Suporte a Múltiplos Formatos  | A biblioteca deve suportar diferentes encodings de campos: **ASCII**, **EBCDIC**, **BCD** (Binary Coded Decimal) e **Binário Puro**. Campos numéricos podem ser representados como strings ASCII ou compactados (Packed BCD). Deve suportar prefixos de tamanho até **LLLLVAR** (4 dígitos, versão 2021).                                                          |
| **[RULE-002]** | Definição Flexível de Campos  | O layout da mensagem (o que é o campo 2, 3, 4, etc.) não deve ser "hardcoded" de forma imutável. Deve ser possível configurar ou instanciar diferentes "Packagers" ou "Dialetos" (ex: Visa, Mastercard, Cielo, Rede) que herdam de uma estrutura base ISO 8583 mas possuem particularidades (tamanho de campos, formato LVAR/LLVAR).                               |
| **[RULE-003]** | Gerenciamento de Bitmaps      | O tratamento dos Bitmaps (Primário, Secundário e Terciário) deve ser automático. Ao setar o campo 65, o Bitmap Secundário deve ser gerado automaticamente. A biblioteca deve validar se o bit correspondente a um campo está ligado antes de tentar ler o campo.                                                                                                   |
| **[RULE-004]** | Tipagem Forte e Validação     | Ao tentar setar um valor em um campo (ex: Campo 4 - Amount), a biblioteca deve validar se o valor respeita o tipo (Numérico), o tamanho fixo (12 chars) ou o tamanho variável máximo (LLVAR/LLLVAR). Exceptions claras com o nome do campo e o erro devem ser lançadas (ex: `Field 4: Expected numeric, got 'ABC'`).                                               |
| **[RULE-005]** | Imutabilidade e Thread-Safety | Instâncias de definição de protocolo (Packagers) devem ser imutáveis e compartilháveis entre threads. O objeto de Mensagem (ISO Msg) pode ser mutável durante sua construção, mas deve oferecer mecanismos para garantir consistência.                                                                                                                             |
| **[RULE-006]** | Compatibilidade Multi-Versão  | A biblioteca deve suportar mensagens nas versões 1987, 1993 e 2021 da ISO 8583. Conforme Annex J: (a) usar bit re-assignments recomendados para campos reservados, (b) adotar tipo Composite (4.4.3) mesmo em versões antigas, (c) expandir campos para LLLLVAR quando recomendado (bits 55/56/110/111/112/115), (d) usar code listings do Annex D para novos DEs. |

## 5. Índice de Histórias

| ID                                                     | Título                                                   | Dependências (Blocked By) |
| :----------------------------------------------------- | :------------------------------------------------------- | :------------------------ |
| [STORY-000](./STORY_STORY-000_CoreInterfaces.md)       | Definição de Interfaces Core e Estrutura do Projeto      | -                         |
| [STORY-001](./STORY_STORY-001_TiposDadosBasicos.md)    | Implementação de Tipos de Dados (Numeric, Alpha, Binary) | STORY-000                 |
| [STORY-002](./STORY_STORY-002_FormattersEncodings.md)  | Formatters (Padder/Align) e Encodings (ASCII/BCD)        | STORY-001                 |
| [STORY-003](./STORY_STORY-003_GerenciamentoBitmaps.md) | Lógica de Bitmaps (Set/Get e Serialização)               | STORY-002                 |
| [STORY-004](./STORY_STORY-004_LengthPrefixes.md)       | Tratamento de Prefixos de Tamanho (Fixed, LVAR, LLVAR)   | STORY-002                 |
| [STORY-005](./STORY_STORY-005_EngineParsingPacking.md) | Engine Principal de Parsing e Packing (Unpack/Pack)      | STORY-003, STORY-004      |
| [STORY-006](./STORY_STORY-006_ConfiguracaoDinamica.md) | Carregamento Dinâmico de Definições (XML/JSON/Code)      | STORY-005                 |
| [STORY-007](./STORY_STORY-007_UtilitiesDump.md)        | Utilitários de Debug (ISO Dump / Hex Dump Log)           | STORY-005                 |
