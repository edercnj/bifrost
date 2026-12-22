# Bifrost v3 — Especificações de Implementação por Funcionalidade

## Guia de leitura e planejamento

Comece por [A história da filial 05](guia/capitulos/livro.md). O guia distingue a ordem em que se entende o produto da [ordem de construção dos sistemas](guia/capitulos/plano.md).

- Para navegar localmente, abra [guia/index.html](guia/index.html) no navegador a partir do clone ou do repositório descompactado. A [edição contínua](guia/continuo.html) reúne os 20 capítulos principais.
- No GitHub, consulte [jornadas de negócio](guia/forge/JORNADAS.md), [fluxos por domínio](guia/forge/FLUXOS.md), [requisitos](guia/capitulos/requisitos.md) e [missão proposta para o Forge](guia/forge/MISSAO.md).
- Antes de implementar, confira as [regras esclarecidas](guia/capitulos/perguntas.md) e as [divergências encontradas](guia/capitulos/decisoes.md). O guia registra propostas e evidências. Os estados das especificações abaixo foram preservados.

> **O que é o v3:** o v3 **não é uma terceira arquitetura**. É o **backlog implementável da arquitetura v2** ([SAD v6.0.0](../v2/README.md)): todo o conteúdo de valor que estava fora do v2 (acervo legado `v1/` e documentos da raiz do repositório) foi transformado em **specs de feature** — cada uma entregável, testável e ordenada pelas dependências entre os sistemas da plataforma.

## Venda presencial e acervo TEF

- [Pinpad ABECS na venda com várias adquirentes](fase-3-control-plane/pinpad-abecs.md) acompanha uma compra com o mesmo AID em duas redes, incluindo carga, seleção, autorização e recuperação.
- [SPEC-032](fase-3-control-plane/SPEC-032-vanir-cargas-emv-bin-mcc.md) define a separação de parâmetros e versões por adquirente. O [índice de manuais](referencias/tef-pinpad/README.md) permite obter e conferir as 12 fontes oficiais no clone.

## 1. Princípios

1. **Alinhamento total ao v2.** Todas as specs assumem os 7 serviços vigentes (Muninn, Heimdall, Svalinn, Vanir, Sindri, Brokkr, Huginn) e a stack atual: Kubernetes 1.29+, PostgreSQL 16 (CloudNativePG), Kafka 3.7 KRaft, Dragonfly (L2), Vault, Keycloak.
2. **Nenhum serviço extinto ressuscita.** Yggdrasil, Mimir e Forseti **não voltam como serviços**. Capacidades legadas de valor viram features dos serviços atuais (ver SPEC-043 e SPEC-044). Tecnologias removidas (YugabyteDB, RabbitMQ, gRPC, MinIO) aparecem apenas como "legado adaptado".
3. **Uma spec = uma feature com valor de entrega.** Cada spec tem objetivo, valor de negócio, critérios de aceite (Gherkin) e Definition of Done próprios.
4. **Dependências explícitas.** O frontmatter `depends_on` de cada spec forma o grafo de entrega da plataforma.
5. **Material normativo não se reescreve.** A norma ISO 8583 e as especificações da Cielo estão em [`referencias/`](referencias/) como material de consulta fiel; as specs apenas as referenciam.

## 2. Estrutura

```text
v3/
├── README.md                      # este arquivo: índice, grafo, fases, convenções
├── _TEMPLATE-spec.md              # template obrigatório de spec
├── FORGE-GAP-ANALYSIS.md          # ferramental: lacunas do Forge × v3 e plano de habilitação
├── referencias/
│   ├── tef-pinpad/                # índice, origens verificáveis e cópias locais ignoradas pelo Git
│   ├── iso8583/                   # norma ISO 8583:2023 + anexos B–J (verbatim do v1)
│   └── dialeto-cielo/             # mapa de bits e matriz de mensagens Cielo (movidos da raiz)
├── fase-0-fundacao/               # SPEC-001..004
├── fase-1-nucleo-iso8583/         # SPEC-010..012
├── fase-2-simulador/              # SPEC-020..024
├── fase-3-control-plane/          # SPEC-030..035
└── fase-4-gateway-valor/          # SPEC-040..044
```

**Convenções:**

- IDs `SPEC-NNN` numerados por dezena de fase (fase 0 = 00x, fase 1 = 01x, ...), deixando espaço para inserções futuras.
- Frontmatter YAML obrigatório: `id`, `title`, `phase`, `services`, `depends_on`, `status` (`proposed | ready | in-progress | done | future`), `sources` (fontes legadas transformadas), `v2_refs` (documentos v2 relacionados).
- Links relativos: v2 é sempre referenciado como `../../v2/...`, referências normativas como `../referencias/...`.

## 3. Catálogo de specs

> **Status atual (2026-08-20):** todas as 23 specs foram refinadas e estão em `status: ready` (DoR atendido, prontas para implementação), com exceção da [SPEC-043](fase-4-gateway-valor/SPEC-043-modulo-liquidacao-conciliacao.md), que permanece `status: future` por decisão de escopo (aguarda priorização de negócio).

### Fase 0 — Fundação e Plataforma de Engenharia

| ID | Spec | Serviços | Depende de | Valor |
| :-- | :-- | :-- | :-- | :-- |
| [SPEC-001](fase-0-fundacao/SPEC-001-ambiente-dev-local.md) | Ambiente de Desenvolvimento Local (Stamp-in-a-Box) | transversal | — | Qualquer dev sobe um Stamp local completo em minutos |
| [SPEC-002](fase-0-fundacao/SPEC-002-golden-templates-engenharia.md) | Golden Templates e Padrões de Engenharia | transversal | — | Consistência de engenharia entre os 7 serviços |
| [SPEC-003](fase-0-fundacao/SPEC-003-fundacao-iac-multicloud.md) | Fundação IaC Multi-Cloud (Terraform-First) | transversal, sindri, brokkr | SPEC-002 | Substrato reproduzível para Stamps em qualquer cloud |
| [SPEC-004](fase-0-fundacao/SPEC-004-baseline-seguranca-plataforma.md) | Baseline de Segurança (Threat Model Consolidado) | transversal | — | Postura de segurança auditável (PCI-DSS) desde o início |

### Fase 1 — Núcleo ISO 8583 (biblioteca b8583)

| ID | Spec | Serviços | Depende de | Valor |
| :-- | :-- | :-- | :-- | :-- |
| [SPEC-010](fase-1-nucleo-iso8583/SPEC-010-b8583-engine-core.md) | b8583 — Engine Core de Parsing/Packing | b8583 | SPEC-002 | Coração de todo o processamento ISO 8583 da plataforma |
| [SPEC-011](fase-1-nucleo-iso8583/SPEC-011-b8583-dialetos-configuracao.md) | b8583 — Dialetos Configuráveis e MTI Multi-Versão | b8583 | SPEC-010 | Múltiplas adquirentes/versões ISO sem fork da lib |
| [SPEC-012](fase-1-nucleo-iso8583/SPEC-012-b8583-dialeto-cielo.md) | b8583 — Dialeto Cielo (TEF Dedicado) | b8583, huginn | SPEC-011 | Primeiro dialeto real; pré-requisito de homologação Cielo |

### Fase 2 — Simulador de Autorizador ISO 8583:1993

| ID | Spec | Serviços | Depende de | Valor |
| :-- | :-- | :-- | :-- | :-- |
| [SPEC-020](fase-2-simulador/SPEC-020-simulador-socket-echo.md) | Simulador — Socket TCP e Echo Test (1804) | simulador | SPEC-010, 011, 001 | Primeiro executável ponta-a-ponta do ecossistema ISO |
| [SPEC-021](fase-2-simulador/SPEC-021-simulador-vendas-1200.md) | Simulador — Vendas Financeiras 1200 | simulador | SPEC-020 | Autorizador funcional para o caso de uso nº 1 do Huginn |
| [SPEC-022](fase-2-simulador/SPEC-022-simulador-cancelamento-preauth.md) | Simulador — Cancelamento (1420) e Pré-Auth/Captura (1100) | simulador | SPEC-021 | Ciclo de vida transacional completo para testes |
| [SPEC-023](fase-2-simulador/SPEC-023-simulador-cadastro-estabelecimentos.md) | Simulador — Cadastro MID/TID e Regras de Comportamento | simulador | SPEC-020 | Cenários determinísticos (timeout/decline) p/ circuit breaker e SiP |
| [SPEC-024](fase-2-simulador/SPEC-024-simulador-produtos-especiais.md) | Simulador — Transporte, Voucher e Sub-Adquirência | simulador | SPEC-021 | Cobre as verticais de negócio futuras do Huginn |

### Fase 3 — Control Plane e Operação

| ID | Spec | Serviços | Depende de | Valor |
| :-- | :-- | :-- | :-- | :-- |
| [SPEC-030](fase-3-control-plane/SPEC-030-svalinn-pki-componentes.md) | Svalinn — Componentes Internos de PKI | svalinn | SPEC-001..004 | PKI é a primeira dependência dura de todos os serviços |
| [SPEC-031](fase-3-control-plane/SPEC-031-vanir-onboarding-merchants.md) | Vanir — Onboarding de Merchants (PJ/PF) c/ Receita Federal | vanir, tools | SPEC-030, 002 | Entrada de clientes reais na plataforma |
| [SPEC-032](fase-3-control-plane/SPEC-032-vanir-cargas-emv-bin-mcc.md) | Vanir — Cargas de Dados Mestre EMV/BIN/MCC | vanir, huginn, muninn | SPEC-031 | Inicialização do pinpad com AIDs e CAPKs por adquirente e identificação de bandeira por BIN |
| [SPEC-033](fase-3-control-plane/SPEC-033-sindri-brokkr-crds-provisionamento.md) | Sindri/Brokkr — CRDs e Máquinas de Estado | sindri, brokkr | SPEC-003, 030 | Stamp e Cell como recursos declarativos |
| [SPEC-034](fase-3-control-plane/SPEC-034-bff-portal-operacional.md) | BFF (bifrost-api) e Portal Operacional | tools | SPEC-031, 033 | Visibilidade operacional para SRE/ops |
| [SPEC-035](fase-3-control-plane/SPEC-035-evacuacao-stamp-rehome.md) | Evacuação de Stamp (ReHome / DR) | sindri, heimdall, vanir, muninn | SPEC-033 | DR de unidade física inteira — disponibilidade 24/7 |

### Fase 4 — Gateway e Valor Transacional

| ID | Spec | Serviços | Depende de | Valor |
| :-- | :-- | :-- | :-- | :-- |
| [SPEC-040](fase-4-gateway-valor/SPEC-040-huginn-homologacao-simulador.md) | Huginn — Homologação contra o Simulador | huginn, simulador | SPEC-012, 021, 022, 023 | Pipeline de certificação e2e antes de adquirente real |
| [SPEC-041](fase-4-gateway-valor/SPEC-041-huginn-preauth-captura.md) | Huginn — Pré-Autorização e Captura | huginn, muninn, vanir | SPEC-040 | Verticais de pré-auth: hotelaria, veículos, combustível |
| [SPEC-042](fase-4-gateway-valor/SPEC-042-huginn-produtos-transporte-voucher-subadquirente.md) | Huginn — Transporte, Voucher e Sub-Adquirência | huginn, vanir, muninn | SPEC-040, 024 | Expansão de receita: transporte urbano, benefícios, marketplaces |
| [SPEC-043](fase-4-gateway-valor/SPEC-043-modulo-liquidacao-conciliacao.md) | Liquidação e Conciliação (Reporting Plane) — `future` | tools | SPEC-040 | Fecha o ciclo financeiro (ex-Forseti, como módulo satélite) |
| [SPEC-044](fase-4-gateway-valor/SPEC-044-gestao-dialetos-parametros-adquirentes.md) | Gestão de Dialetos e Parâmetros de Adquirentes | vanir, huginn, b8583 | SPEC-012, 032, 040 | Nova adquirente sem deploy (delta do ex-Mimir) |

## 4. Grafo de dependências e plano de entrega

```mermaid
graph TD
    F0["Fase 0: Fundação<br/>SPEC-001..004"] --> F1["Fase 1: b8583<br/>SPEC-010..012"]
    F1 --> F2["Fase 2: Simulador<br/>SPEC-020..024"]
    F0 --> F3["Fase 3: Control Plane<br/>SPEC-030..035"]
    F2 --> F4["Fase 4: Gateway e Valor<br/>SPEC-040..044"]
    F3 --> F4
```

- **Fase 0 — Fundação:** dev env, templates, IaC, segurança. Equivale ao "Nível 0 — Alicerce" do roadmap legado (`v1/IMPLEMENTATION_ROADMAP.md`), adaptado à stack v2.
- **Fase 1 — Núcleo ISO:** a biblioteca `b8583` não depende de nenhum serviço da plataforma — é antecipada como valor testável imediato e pode rodar **em paralelo com a Fase 3**.
- **Fase 2 — Simulador:** primeiro sistema executável e demonstrável; vira ferramenta permanente de QA/homologação. Depende só da Fase 1.
- **Fase 3 — Control Plane:** ordem interna herdada do roadmap legado, adaptada (sem Yggdrasil): **Svalinn (030) → Vanir (031, 032) e Sindri/Brokkr (033) → BFF/Portal (034) → Evacuação (035)**. Heimdall e Muninn são implementados diretamente das specs v2 (autocontidas); a Fase 3 detalha o que o v2 referencia mas não especifica.
- **Fase 4 — Gateway e Valor:** a homologação Huginn×Simulador (040) é o marco de maior valor — gateway certificável fim-a-fim. Depois: pré-auth (041), produtos especiais (042), parâmetros de adquirentes (044) e, como escopo futuro, liquidação (043).

**Paralelismo permitido:** F1/F2 em paralelo com F3; dentro da F2, 021 ∥ 023; dentro da F3, 031 ∥ 033 após 030.

## 5. Origem do conteúdo e exclusões

Transformações realizadas a partir do acervo não-v2:

| Conteúdo de origem | Destino no v3 |
| :-- | :-- |
| `v1/.dev-environment/*` | SPEC-001 |
| `v1/.templates/golden-template-*.md`, `v1/Bifrost/docs/components/bifrost-core.md`, `v1/.patterns/components.md` | SPEC-002 |
| `v1/Bifrost/docs/{bifrost-provisioning-plan,FOUNDATIONAL-ARCHITECTURE}.md`, `v1/crossplane-vs-terraform-analysis.md` | SPEC-003 |
| `v1/Bifrost/docs/security/*` + `v1/<serviço>/docs/security/*` | SPEC-004 (consolidado) |
| `v1/Bifrost/docs/stories/BIF-000/*` (lib ISO) | SPEC-010, SPEC-011 |
| `cielo_mapa_bits.md`, `cielo_messages.md` (raiz) | `referencias/dialeto-cielo/` + SPEC-012 |
| `v1/Bifrost/docs/stories/BIF-001/*` (simulador) | SPEC-020..024 e insumo das SPEC-041/042 |
| `v1/Bifrost/docs/iso8583/*` (norma) | `referencias/iso8583/` (verbatim) |
| `v1/Svalinn/docs/*` | SPEC-030 |
| `v1/Vanir/docs/*`, `v1/Vanir/infra/db/seeds/*.sql` | SPEC-031, SPEC-032 |
| `v1/Bifrost/docs/components/bifrost-controller.md`, `v1/Sindri/docs/*`, `v1/Brokkr/docs/*` | SPEC-033 |
| `v1/Bifrost/docs/components/bifrost-api.md` | SPEC-034 |
| `v1/Bifrost/docs/flows/FLUXO-EVACUACAO-STAMP.md` | SPEC-035 |
| `v1/Forseti/docs/*` | SPEC-043 (`status: future`, módulo — não serviço) |
| `v1/Mimir/docs/*` | SPEC-044 (apenas o delta de governança) |

**Excluído do v3 (com justificativa):**

- `v1/.agents/`, `v1/.prompts/` — tooling de IA para desenvolvimento assistido, não é feature do produto; eventual migração para tooling do repositório é decisão separada.
- `v1/Yggdrasil/**` — substituído por PostgreSQL/CloudNativePG ([ADR-028](../v2/adrs/decisoes-arquiteturais.md)); nenhuma capacidade a resgatar que o v2 não cubra.
- `v1/Bifrost/docs/spec/api/gRPC/default.proto` e demais contratos gRPC — gRPC removido no v2 (4.0.0).
- `v1/<serviço>/docs/ARCHITECTURE-OVERVIEW.md` dos 7 serviços vigentes — o v2 é a fonte única de verdade por serviço; o v3 minera apenas fluxos/componentes que o v2 não detalha.
- `v1/IMPLEMENTATION_ROADMAP.md`, `v1/README.md`, `v1/Bifrost/docs/ARCHITECTURE-OVERVIEW.md` — substituídos pelo plano de fases deste README (ordem preservada, sem os serviços extintos).

O diretório `v1/` permanece no repositório como acervo histórico; sua remoção é uma decisão futura e separada.

> **Ferramental de implementação.** O Bifrost será desenvolvido com o [Forge](https://github.com/edercnj/forge). A análise de quais elementos de arquitetura declarados nestas specs o Forge ainda não sabe representar/gerar/testar/barrar — e o plano do que precisa ser acrescentado a ele — está em [`FORGE-GAP-ANALYSIS.md`](FORGE-GAP-ANALYSIS.md). Esse documento **não altera nenhuma spec**: é backlog do repositório `forge`.

## 6. Ciclo de vida de uma spec

`proposed` → `ready` (refinada, DoR atendido) → `in-progress` → `done`. Specs marcadas `future` (ex.: SPEC-043) aguardam priorização de negócio antes de entrar no fluxo. Toda mudança de status é feita via PR alterando o frontmatter.

O refinamento `proposed` → `ready` de todas as specs foi concluído em 2026-08-20 e incluiu: contratos REST com exemplos JSON completos e códigos de status; eventos Kafka com tópico canônico, chave de partição, payload e semântica de entrega; DDL PostgreSQL com PK/FK/índices/particionamento; máquinas de estado completas (Mermaid + tabelas de transição); matrizes de bits ISO 8583 exaustivas por fluxo; runbooks operacionais com RTO; critérios de aceite Gherkin cobrindo erros e resiliência; planos de entrega em fatias (S1..Sn) com tamanho P/M/G e DoR/DoD verificáveis; e unificação de todos os nomes de tópicos ao glossário canônico (`bifrost.masterdata.changes`, `bifrost.security.{certs,crl,artifacts}`, `bifrost.infra.{stamps,cells}`, `bifrost.payments.transactions`, `bifrost.reconciliation`).
