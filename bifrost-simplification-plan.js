const fs = require("fs");
const { Document, Packer, Paragraph, TextRun, Table, TableRow, TableCell, 
        Header, Footer, AlignmentType, HeadingLevel, BorderStyle, WidthType, 
        ShadingType, PageNumber, PageBreak, LevelFormat, TableOfContents,
        TabStopType, TabStopPosition } = require("docx");

const FONT = "Arial";
const PAGE_W = 12240;
const PAGE_H = 15840;
const MARGIN = 1440;
const CONTENT_W = PAGE_W - 2 * MARGIN; // 9360

const border = { style: BorderStyle.SINGLE, size: 1, color: "CCCCCC" };
const borders = { top: border, bottom: border, left: border, right: border };
const noBorders = { top: { style: BorderStyle.NONE }, bottom: { style: BorderStyle.NONE }, left: { style: BorderStyle.NONE }, right: { style: BorderStyle.NONE } };
const cellMargins = { top: 80, bottom: 80, left: 120, right: 120 };

function hCell(text, width) {
  return new TableCell({
    borders, width: { size: width, type: WidthType.DXA },
    shading: { fill: "1B3A5C", type: ShadingType.CLEAR },
    margins: cellMargins,
    children: [new Paragraph({ children: [new TextRun({ text, bold: true, color: "FFFFFF", font: FONT, size: 20 })] })]
  });
}

function cell(text, width, opts = {}) {
  const runs = Array.isArray(text) ? text : [new TextRun({ text, font: FONT, size: 20, ...opts })];
  return new TableCell({
    borders, width: { size: width, type: WidthType.DXA },
    shading: opts.fill ? { fill: opts.fill, type: ShadingType.CLEAR } : undefined,
    margins: cellMargins,
    children: [new Paragraph({ children: runs })]
  });
}

function heading(text, level) {
  return new Paragraph({ heading: level, spacing: { before: level === HeadingLevel.HEADING_1 ? 360 : 240, after: 200 },
    children: [new TextRun({ text, font: FONT, bold: true, size: level === HeadingLevel.HEADING_1 ? 32 : level === HeadingLevel.HEADING_2 ? 26 : 22, color: "1B3A5C" })] });
}

function para(text, opts = {}) {
  const runs = Array.isArray(text) ? text : [new TextRun({ text, font: FONT, size: 22, ...opts })];
  return new Paragraph({ spacing: { after: 160 }, children: runs, alignment: opts.align });
}

function bold(text) { return new TextRun({ text, font: FONT, size: 22, bold: true }); }
function normal(text) { return new TextRun({ text, font: FONT, size: 22 }); }
function italic(text) { return new TextRun({ text, font: FONT, size: 22, italics: true }); }
function colored(text, color) { return new TextRun({ text, font: FONT, size: 22, color }); }

// Build document
const doc = new Document({
  styles: {
    default: { document: { run: { font: FONT, size: 22 } } },
    paragraphStyles: [
      { id: "Heading1", name: "Heading 1", basedOn: "Normal", next: "Normal", quickFormat: true,
        run: { size: 32, bold: true, font: FONT, color: "1B3A5C" },
        paragraph: { spacing: { before: 360, after: 200 }, outlineLevel: 0 } },
      { id: "Heading2", name: "Heading 2", basedOn: "Normal", next: "Normal", quickFormat: true,
        run: { size: 26, bold: true, font: FONT, color: "1B3A5C" },
        paragraph: { spacing: { before: 240, after: 180 }, outlineLevel: 1 } },
      { id: "Heading3", name: "Heading 3", basedOn: "Normal", next: "Normal", quickFormat: true,
        run: { size: 22, bold: true, font: FONT, color: "1B3A5C" },
        paragraph: { spacing: { before: 200, after: 120 }, outlineLevel: 2 } },
    ]
  },
  numbering: {
    config: [
      { reference: "bullets", levels: [
        { level: 0, format: LevelFormat.BULLET, text: "\u2022", alignment: AlignmentType.LEFT,
          style: { paragraph: { indent: { left: 720, hanging: 360 } } } },
        { level: 1, format: LevelFormat.BULLET, text: "\u25CB", alignment: AlignmentType.LEFT,
          style: { paragraph: { indent: { left: 1440, hanging: 360 } } } }
      ]},
      { reference: "numbers", levels: [
        { level: 0, format: LevelFormat.DECIMAL, text: "%1.", alignment: AlignmentType.LEFT,
          style: { paragraph: { indent: { left: 720, hanging: 360 } } } }
      ]},
      { reference: "numbers2", levels: [
        { level: 0, format: LevelFormat.DECIMAL, text: "%1.", alignment: AlignmentType.LEFT,
          style: { paragraph: { indent: { left: 720, hanging: 360 } } } }
      ]},
      { reference: "numbers3", levels: [
        { level: 0, format: LevelFormat.DECIMAL, text: "%1.", alignment: AlignmentType.LEFT,
          style: { paragraph: { indent: { left: 720, hanging: 360 } } } }
      ]},
    ]
  },
  sections: [{
    properties: {
      page: {
        size: { width: PAGE_W, height: PAGE_H },
        margin: { top: MARGIN, right: MARGIN, bottom: MARGIN, left: MARGIN }
      }
    },
    headers: {
      default: new Header({ children: [
        new Paragraph({
          border: { bottom: { style: BorderStyle.SINGLE, size: 6, color: "1B3A5C", space: 1 } },
          children: [
            new TextRun({ text: "Bifrost Platform", font: FONT, size: 18, bold: true, color: "1B3A5C" }),
            new TextRun({ text: "\tPlano de Simplificação Arquitetural", font: FONT, size: 18, color: "666666" })
          ],
          tabStops: [{ type: TabStopType.RIGHT, position: TabStopPosition.MAX }]
        })
      ]})
    },
    footers: {
      default: new Footer({ children: [
        new Paragraph({
          alignment: AlignmentType.CENTER,
          children: [
            new TextRun({ text: "Confidencial — ", font: FONT, size: 16, color: "999999" }),
            new TextRun({ text: "Página ", font: FONT, size: 16, color: "999999" }),
            new TextRun({ children: [PageNumber.CURRENT], font: FONT, size: 16, color: "999999" })
          ]
        })
      ]})
    },
    children: [
      // ===== COVER =====
      new Paragraph({ spacing: { before: 2400 }, children: [] }),
      new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 200 },
        children: [new TextRun({ text: "BIFROST PLATFORM", font: FONT, size: 48, bold: true, color: "1B3A5C" })] }),
      new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 600 },
        border: { bottom: { style: BorderStyle.SINGLE, size: 8, color: "1B3A5C", space: 1 } },
        children: [new TextRun({ text: "Plano de Simplificação Arquitetural", font: FONT, size: 32, color: "4472C4" })] }),
      new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 120 },
        children: [new TextRun({ text: "Análise dos 11 Módulos e Recomendações de Consolidação", font: FONT, size: 24, color: "666666" })] }),
      new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 1200 },
        children: [new TextRun({ text: "Fevereiro 2026", font: FONT, size: 22, color: "999999" })] }),

      new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 120 },
        children: [new TextRun({ text: "Preparado para: Eder (edercnj@gmail.com)", font: FONT, size: 20, color: "666666" })] }),
      new Paragraph({ alignment: AlignmentType.CENTER,
        children: [new TextRun({ text: "Gerado por análise automatizada dos ARCHITECTURE-OVERVIEW.md", font: FONT, size: 20, color: "666666", italics: true })] }),

      new PageBreak(),

      // ===== TOC =====
      heading("Sumário", HeadingLevel.HEADING_1),
      new TableOfContents("Sumário", { hyperlink: true, headingStyleRange: "1-3" }),
      new PageBreak(),

      // ===== 1. EXECUTIVE SUMMARY =====
      heading("1. Diagnóstico Executivo", HeadingLevel.HEADING_1),
      para([
        normal("A plataforma Bifrost possui hoje "),
        bold("11 módulos de nível macro"),
        normal(" (Huginn, Muninn, Yggdrasil, Heimdall, Svalinn, Vanir, Forseti, Mimir, Sindri, Brokkr, Bifrost) que, ao serem decompostos em sub-componentes deployáveis, resultam em aproximadamente "),
        bold("40+ serviços individuais"),
        normal(". Este documento analisa cada módulo e propõe um plano de simplificação que reduz a complexidade sem perder robustez.")
      ]),

      heading("1.1 Problema Identificado", HeadingLevel.HEADING_2),
      para("A análise dos architecture overviews revelou os seguintes problemas sistêmicos:"),

      new Paragraph({ numbering: { reference: "numbers", level: 0 }, spacing: { after: 100 },
        children: [bold("Over-decomposition: "), normal("Módulos como Yggdrasil (7 sub-componentes) e Forseti (4 sub-componentes) possuem granularidade excessiva para o estágio atual do projeto.")] }),
      new Paragraph({ numbering: { reference: "numbers", level: 0 }, spacing: { after: 100 },
        children: [bold("Duplicação funcional: "), normal("Mimir foi separado do Vanir mas compartilha a mesma infraestrutura (YugabyteDB, RabbitMQ, Sidecar). Heimdall é essencialmente um publisher de arquivos JSON estáticos.")] }),
      new Paragraph({ numbering: { reference: "numbers", level: 0 }, spacing: { after: 100 },
        children: [bold("Complexidade conceitual: "), normal("Conceitos como blockchain privada (Bifrost Chain), Merkle Trees, Proof-of-Authority, e Oracle Pattern adicionam peso conceitual desproporcional ao valor entregue num simulador/plataforma de pagamentos.")] }),
      new Paragraph({ numbering: { reference: "numbers", level: 0 }, spacing: { after: 100 },
        children: [bold("Blast radius documental: "), normal("Cada módulo tem documentação de 500-800 linhas com ADRs, glossários e diagramas C4 redundantes, gerando ~7.000+ linhas de documentação arquitetural total.")] }),

      heading("1.2 Visão Geral dos Módulos Atuais", HeadingLevel.HEADING_2),

      new Table({
        width: { size: CONTENT_W, type: WidthType.DXA },
        columnWidths: [1400, 1200, 1200, 2000, 3560],
        rows: [
          new TableRow({ children: [
            hCell("Módulo", 1400), hCell("Tipo", 1200), hCell("Stack", 1200), hCell("Sub-serviços", 2000), hCell("Responsabilidade", 3560)
          ]}),
          new TableRow({ children: [
            cell("Huginn", 1400, { bold: true }), cell("Service", 1200), cell("Java 21", 1200),
            cell("gateway, core, connectors(3), sidecar", 2000), cell("Orquestração de transações, motor de regras", 3560)
          ]}),
          new TableRow({ children: [
            cell("Muninn", 1400, { bold: true, fill: "F2F7FB" }), cell("SDK", 1200, { fill: "F2F7FB" }), cell("Polyglot", 1200, { fill: "F2F7FB" }),
            cell("5 SDKs (Android, iOS, C++, TS, Go)", 2000, { fill: "F2F7FB" }), cell("Smart routing (CSLB), offline, journaling", 3560, { fill: "F2F7FB" })
          ]}),
          new TableRow({ children: [
            cell("Yggdrasil", 1400, { bold: true }), cell("Service", 1200), cell("Java 21", 1200),
            cell("sidecar, ledger, world-state, topology, cache, calculator, controller", 2000), cell("Data Grid, Ledger, Cache, Sidecar Proxy", 3560)
          ]}),
          new TableRow({ children: [
            cell("Heimdall", 1400, { bold: true, fill: "F2F7FB" }), cell("Service", 1200, { fill: "F2F7FB" }), cell("Java 21", 1200, { fill: "F2F7FB" }),
            cell("publisher, CDN, MinIO", 2000, { fill: "F2F7FB" }), cell("Discovery, topology map distribution", 3560, { fill: "F2F7FB" })
          ]}),
          new TableRow({ children: [
            cell("Svalinn", 1400, { bold: true }), cell("Service", 1200), cell("Java 21", 1200),
            cell("core, vault-agent, spire-server", 2000), cell("PKI, mTLS, Consensus Authority (PoA)", 3560)
          ]}),
          new TableRow({ children: [
            cell("Vanir", 1400, { bold: true, fill: "F2F7FB" }), cell("Service", 1200, { fill: "F2F7FB" }), cell("Java 21", 1200, { fill: "F2F7FB" }),
            cell("core, api, controller (CDC)", 2000, { fill: "F2F7FB" }), cell("Master Data Hub, Placement Engine", 3560, { fill: "F2F7FB" })
          ]}),
          new TableRow({ children: [
            cell("Forseti", 1400, { bold: true }), cell("Service", 1200), cell("Java 21", 1200),
            cell("worker, ledger, api, scheduler", 2000), cell("Settlement, Clearing, Reconciliation", 3560)
          ]}),
          new TableRow({ children: [
            cell("Mimir", 1400, { bold: true, fill: "F2F7FB" }), cell("Service", 1200, { fill: "F2F7FB" }), cell("Java/Python", 1200, { fill: "F2F7FB" }),
            cell("core, api, ingester (Python)", 2000, { fill: "F2F7FB" }), cell("EMV parameters, BIN, CAPK", 3560, { fill: "F2F7FB" })
          ]}),
          new TableRow({ children: [
            cell("Sindri", 1400, { bold: true }), cell("Operator", 1200), cell("Go/Java", 1200),
            cell("controller, api, state-store", 2000), cell("Global infra provisioning", 3560)
          ]}),
          new TableRow({ children: [
            cell("Brokkr", 1400, { bold: true, fill: "F2F7FB" }), cell("Operator", 1200, { fill: "F2F7FB" }), cell("Go", 1200, { fill: "F2F7FB" }),
            cell("operator, forge, reconciler, metrics", 2000, { fill: "F2F7FB" }), cell("Local cell lifecycle management", 3560, { fill: "F2F7FB" })
          ]}),
          new TableRow({ children: [
            cell("Bifrost", 1400, { bold: true }), cell("Spec", 1200), cell("N/A", 1200),
            cell("N/A (documento)", 2000), cell("Platform governance, architecture spec", 3560)
          ]}),
        ]
      }),

      new PageBreak(),

      // ===== 2. RECOMMENDATIONS =====
      heading("2. Plano de Consolidação — De 11 para 7 Módulos", HeadingLevel.HEADING_1),

      para([
        normal("A proposta principal é consolidar os 11 módulos atuais em "),
        bold("7 módulos lógicos"),
        normal(", eliminando separações artificiais e reduzindo sub-componentes internos. Estimativa: de ~40+ serviços para ~20 serviços deployáveis.")
      ]),

      // === 2.1 ===
      heading("2.1 Fusão: Mimir → Vanir (Payment Protocols como sub-módulo)", HeadingLevel.HEADING_2),

      para([bold("Impacto: "), colored("ALTO — Elimina 1 módulo inteiro", "C00000")]),

      para("O Mimir foi originalmente um sub-módulo do Vanir (versão 1.0.0) e foi separado na v2.0.0 para \"isolar volatilidade técnica da volatilidade de negócio\" (ADR-MIMIR-001). Porém, na prática, Mimir e Vanir compartilham a mesma infraestrutura (YugabyteDB, RabbitMQ, Yggdrasil Sidecar) e o mesmo Control Plane."),

      para([bold("Justificativa:")]),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("BINs, AIDs e CAPKs são Master Data — mesma natureza dos Merchants e Terminals gerenciados pelo Vanir")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("O BIN Lookup (< 5ms) pode ser um endpoint dedicado dentro do Vanir API com cache L1/L2 separado")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("O Python Ingester (ETL de mandates) pode ser um job scheduled dentro do Vanir Controller")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("A separação atual gera 2 APIs, 2 cores, 2 controllers, 2 conjuntos de métricas — overhead operacional desnecessário")] }),

      para([bold("Resultado: "), normal("Vanir passa a ter 2 domínios internos: Master Data + Payment Protocols. Internamente, o código pode manter packages separados sem precisar de deploy separado.")]),

      // === 2.2 ===
      heading("2.2 Fusão: Heimdall → Vanir (Topology como feature)", HeadingLevel.HEADING_2),

      para([bold("Impacto: "), colored("MÉDIO — Elimina 1 módulo inteiro", "C00000")]),

      para("O Heimdall é essencialmente um publisher de arquivos JSON estáticos que reage a eventos do Brokkr e Vanir. Toda a sua complexidade se resume a: escutar evento → gerar JSON → assinar → publicar no MinIO. Isso não justifica um módulo com documentação de 500+ linhas e deploy independente."),

      para([bold("Justificativa:")]),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("O Vanir já é o produtor dos dados de placement (Merchant → Home Stamp)")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("O publisher pode ser um worker/job dentro do Vanir que reage aos próprios eventos de placement")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("A assinatura ECDSA P-256 já seria delegada ao Svalinn de qualquer forma")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("MinIO como storage de topology maps continua sendo usado, apenas o publisher muda de endereço")] }),

      para([bold("Resultado: "), normal("Vanir ganha um \"TopologyPublisher\" interno. O Muninn SDK continua buscando mapas de topology do MinIO/CDN exatamente como antes — a interface externa não muda.")]),

      // === 2.3 ===
      heading("2.3 Simplificação: Yggdrasil (de 7 para 3 sub-componentes)", HeadingLevel.HEADING_2),

      para([bold("Impacto: "), colored("MUITO ALTO — Reduz complexidade interna drasticamente", "C00000")]),

      para("O Yggdrasil é o módulo mais complexo, com 7 sub-componentes. A proposta é consolidar para 3:"),

      new Table({
        width: { size: CONTENT_W, type: WidthType.DXA },
        columnWidths: [2340, 2340, 4680],
        rows: [
          new TableRow({ children: [
            hCell("Atual (7)", 2340), hCell("Proposto (3)", 2340), hCell("O que absorve", 4680)
          ]}),
          new TableRow({ children: [
            cell("Sidecar (Verifier)", 2340), cell([bold("Sidecar")], 2340),
            cell("Mantém: proxy de dados, cache L1 (Caffeine), mTLS, SiP buffer. Absorve funções do Cache sub-componente.", 4680)
          ]}),
          new TableRow({ children: [
            cell("Ledger + Calculator/Streamer", 2340, { fill: "F2F7FB" }), cell([bold("Data Engine")], 2340, { fill: "F2F7FB" }),
            cell("Consolida: immuDB (ledger), Merkle proofs, CDC/streaming. Um único serviço que gerencia a camada de dados imutável.", 4680, { fill: "F2F7FB" })
          ]}),
          new TableRow({ children: [
            cell("World State + Topology + Controller", 2340), cell([bold("Store Controller")], 2340),
            cell("Consolida: YugabyteDB access, topology management, orchestration. O \"cérebro\" que coordena a replicação.", 4680)
          ]}),
        ]
      }),

      para([bold("Justificativa:")]),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("O Cache sub-componente (Dragonfly + Caffeine) não precisa de deploy separado — cache L1 é in-process no Sidecar e L2 (Dragonfly) é infraestrutura")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("Calculator e Streamer são funções do mesmo pipeline de dados — não há razão para separação")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("World State e Topology são ambos \"visões\" do YugabyteDB gerenciadas pelo Controller")] }),

      // === 2.4 ===
      heading("2.4 Simplificação: Forseti (de 4 para 2 sub-componentes)", HeadingLevel.HEADING_2),

      para([bold("Impacto: "), colored("MÉDIO — Reduz serviços internos", "4472C4")]),

      para("Forseti atualmente tem 4 sub-componentes: worker, ledger, api, scheduler. Proposta: consolidar para 2:"),

      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [bold("Forseti Engine: "), normal("consolida worker + ledger + scheduler. O ledger é uma abstração de código (double-entry bookkeeping), não precisa ser um serviço separado. O scheduler é um cron job interno.")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [bold("Forseti API: "), normal("mantém-se como gateway de consultas para backoffice.")] }),

      // === 2.5 ===
      heading("2.5 Simplificação: Huginn (manter, mas reduzir connectors)", HeadingLevel.HEADING_2),

      para([bold("Impacto: "), colored("BAIXO — Ajuste de nomenclatura", "4472C4")]),

      para("Huginn está bem estruturado. A única recomendação é tratar os connectors (Cielo, Rede, Stone) como adapters do mesmo deployment, não como serviços separados com deployment independente, a menos que haja requisito real de isolamento de falha."),

      // === 2.6 ===
      heading("2.6 Manter como estão: Svalinn, Sindri, Brokkr, Muninn", HeadingLevel.HEADING_2),

      para([bold("Impacto: "), colored("NENHUM — Módulos já adequados", "008000")]),

      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [bold("Svalinn: "), normal("PKI e segurança devem ser isolados por natureza. Manter.")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [bold("Sindri + Brokkr: "), normal("Global vs Local infrastructure management é uma separação natural. Sindri cria Stamps, Brokkr cria Cells. Manter.")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [bold("Muninn: "), normal("SDK client-side é naturalmente isolado. Manter.")] }),

      new PageBreak(),

      // ===== 3. RESULTADO =====
      heading("3. Visão Consolidada — Arquitetura Proposta", HeadingLevel.HEADING_1),

      new Table({
        width: { size: CONTENT_W, type: WidthType.DXA },
        columnWidths: [1500, 1500, 2200, 4160],
        rows: [
          new TableRow({ children: [
            hCell("Módulo", 1500), hCell("Tipo", 1500), hCell("Serviços Deploy", 2200), hCell("Responsabilidade", 4160)
          ]}),
          new TableRow({ children: [
            cell([bold("Huginn")], 1500), cell("Service", 1500), cell("gateway + core + connectors", 2200),
            cell("Transaction orchestration, business rules, acquirer connectors", 4160)
          ]}),
          new TableRow({ children: [
            cell([bold("Muninn")], 1500, { fill: "F2F7FB" }), cell("SDK", 1500, { fill: "F2F7FB" }), cell("5 SDKs", 2200, { fill: "F2F7FB" }),
            cell("Smart routing (CSLB), offline, journaling, Merkle proof verification", 4160, { fill: "F2F7FB" })
          ]}),
          new TableRow({ children: [
            cell([bold("Yggdrasil")], 1500), cell("Service", 1500), cell("sidecar + data-engine + store-controller", 2200),
            cell("Data Grid, Ledger, Cache, Sidecar proxy (de 7 para 3 sub-componentes)", 4160)
          ]}),
          new TableRow({ children: [
            cell([bold("Vanir")], 1500, { fill: "E8F5E9" }), cell("Service", 1500, { fill: "E8F5E9" }), cell("core + api + controller + topology-publisher", 2200, { fill: "E8F5E9" }),
            cell("Master Data + Payment Protocols (BIN/EMV/CAPK) + Topology Publishing (absorveu Mimir + Heimdall)", 4160, { fill: "E8F5E9" })
          ]}),
          new TableRow({ children: [
            cell([bold("Svalinn")], 1500, { fill: "F2F7FB" }), cell("Service", 1500, { fill: "F2F7FB" }), cell("core + vault-agent", 2200, { fill: "F2F7FB" }),
            cell("PKI Authority, mTLS, Consensus Authority (PoA)", 4160, { fill: "F2F7FB" })
          ]}),
          new TableRow({ children: [
            cell([bold("Forseti")], 1500), cell("Service", 1500), cell("engine + api", 2200),
            cell("Settlement, Clearing, Reconciliation, CNAB (de 4 para 2 sub-componentes)", 4160)
          ]}),
          new TableRow({ children: [
            cell([bold("Sindri/Brokkr")], 1500, { fill: "F2F7FB" }), cell("Operators", 1500, { fill: "F2F7FB" }), cell("sindri-controller + sindri-api + brokkr-operator", 2200, { fill: "F2F7FB" }),
            cell("Infrastructure provisioning (global Stamps) + Cell lifecycle (local)", 4160, { fill: "F2F7FB" })
          ]}),
        ]
      }),

      para({ spacing: { before: 240 } }),
      para([bold("Resultado quantitativo:")]),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("Módulos: 11 → 7 ("), colored("-36%", "C00000"), normal(")")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("Serviços deployáveis estimados: ~40+ → ~20 ("), colored("-50%", "C00000"), normal(")")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("Documentação arquitetural: ~7.000 linhas → ~4.000 linhas ("), colored("-43%", "C00000"), normal(")")] }),

      new PageBreak(),

      // ===== 4. DOCUMENTATION SIMPLIFICATION =====
      heading("4. Plano de Simplificação da Documentação", HeadingLevel.HEADING_1),

      heading("4.1 Problema Atual", HeadingLevel.HEADING_2),
      para("Cada ARCHITECTURE-OVERVIEW.md segue um \"Golden Template\" com 13 seções obrigatórias, muitas das quais são redundantes entre módulos (Glossário, Stack, ADRs, Observabilidade, Governance). Isso gera:"),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("Repetição: Stack tecnológico (Java 21 / Quarkus 3.17.2 / YugabyteDB) aparece em 8 dos 11 documentos")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("Glossários inflados: termos como \"Stamp\", \"Cell\", \"mTLS\" são redefinidos em cada documento")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("Seções de Observabilidade idênticas: padrão OpenTelemetry copiado em cada módulo")] }),
      new Paragraph({ numbering: { reference: "bullets", level: 0 }, spacing: { after: 80 },
        children: [normal("ADRs dispersos: cada módulo lista seus ADRs mas muitos são globais (observabilidade, YugabyteDB, event sourcing)")] }),

      heading("4.2 Proposta: Documentação em 3 Camadas", HeadingLevel.HEADING_2),

      new Table({
        width: { size: CONTENT_W, type: WidthType.DXA },
        columnWidths: [1800, 3000, 4560],
        rows: [
          new TableRow({ children: [
            hCell("Camada", 1800), hCell("Arquivo", 3000), hCell("Conteúdo", 4560)
          ]}),
          new TableRow({ children: [
            cell([bold("Global")], 1800), cell("docs/PLATFORM-ARCHITECTURE.md", 3000),
            cell("Glossário unificado, Stack global, ADRs globais, Observabilidade padrão, Security baseline, Dependency graph. Um único documento de ~300 linhas.", 4560)
          ]}),
          new TableRow({ children: [
            cell([bold("Módulo")], 1800, { fill: "F2F7FB" }), cell("{Module}/docs/ARCHITECTURE.md", 3000, { fill: "F2F7FB" }),
            cell("Apenas: Sumário Executivo, Componentes internos, Fluxos dinâmicos, Interfaces/Contratos, Dependências. Sem glossário (referencia o global), sem stack repetido, sem observabilidade. ~150-200 linhas.", 4560, { fill: "F2F7FB" })
          ]}),
          new TableRow({ children: [
            cell([bold("Decisão")], 1800), cell("docs/adrs/ADR-NNN.md", 3000),
            cell("ADRs centralizados num único diretório. Cada módulo referencia por ID, não copia o conteúdo.", 4560)
          ]}),
        ]
      }),

      heading("4.3 Template Simplificado para Módulos", HeadingLevel.HEADING_2),
      para("Cada ARCHITECTURE.md de módulo teria apenas 5 seções (em vez de 13):"),

      new Paragraph({ numbering: { reference: "numbers2", level: 0 }, spacing: { after: 80 },
        children: [bold("Sumário Executivo"), normal(" — O que faz, por que existe, fronteiras (2-3 parágrafos)")] }),
      new Paragraph({ numbering: { reference: "numbers2", level: 0 }, spacing: { after: 80 },
        children: [bold("Componentes e Deploy"), normal(" — Tabela de sub-serviços com responsabilidade de cada um")] }),
      new Paragraph({ numbering: { reference: "numbers2", level: 0 }, spacing: { after: 80 },
        children: [bold("Fluxos Dinâmicos"), normal(" — Diagramas de sequência dos 3-5 fluxos principais (Mermaid)")] }),
      new Paragraph({ numbering: { reference: "numbers2", level: 0 }, spacing: { after: 80 },
        children: [bold("Interfaces (Contratos)"), normal(" — Protobuf, REST endpoints, eventos RabbitMQ")] }),
      new Paragraph({ numbering: { reference: "numbers2", level: 0 }, spacing: { after: 80 },
        children: [bold("Dependências"), normal(" — Tabela de dependências com criticidade e mitigação")] }),

      heading("4.4 Redução Estimada por Módulo", HeadingLevel.HEADING_2),

      new Table({
        width: { size: CONTENT_W, type: WidthType.DXA },
        columnWidths: [2340, 2340, 2340, 2340],
        rows: [
          new TableRow({ children: [
            hCell("Módulo", 2340), hCell("Linhas Atual", 2340), hCell("Linhas Proposto", 2340), hCell("Redução", 2340)
          ]}),
          new TableRow({ children: [cell("Yggdrasil", 2340), cell("~720", 2340), cell("~200", 2340), cell("-72%", 2340, { color: "C00000" })]}),
          new TableRow({ children: [cell("Muninn", 2340, {fill:"F2F7FB"}), cell("~993", 2340, {fill:"F2F7FB"}), cell("~250", 2340, {fill:"F2F7FB"}), cell("-75%", 2340, {fill:"F2F7FB", color: "C00000"})]}),
          new TableRow({ children: [cell("Forseti", 2340), cell("~793", 2340), cell("~200", 2340), cell("-75%", 2340, { color: "C00000" })]}),
          new TableRow({ children: [cell("Vanir (+ Mimir + Heimdall)", 2340, {fill:"F2F7FB"}), cell("~1.900 (3 docs)", 2340, {fill:"F2F7FB"}), cell("~350", 2340, {fill:"F2F7FB"}), cell("-82%", 2340, {fill:"F2F7FB", color: "C00000"})]}),
          new TableRow({ children: [cell("Huginn", 2340), cell("~600", 2340), cell("~180", 2340), cell("-70%", 2340, { color: "C00000" })]}),
          new TableRow({ children: [cell("Svalinn", 2340, {fill:"F2F7FB"}), cell("~550", 2340, {fill:"F2F7FB"}), cell("~180", 2340, {fill:"F2F7FB"}), cell("-67%", 2340, {fill:"F2F7FB", color: "C00000"})]}),
          new TableRow({ children: [cell("Sindri + Brokkr", 2340), cell("~700 (2 docs)", 2340), cell("~250", 2340), cell("-64%", 2340, { color: "C00000" })]}),
          new TableRow({ children: [
            cell([bold("TOTAL")], 2340, { fill: "E8F5E9" }), cell([bold("~7.000+")], 2340, { fill: "E8F5E9" }),
            cell([bold("~1.600 + 300 (global)")], 2340, { fill: "E8F5E9" }), cell([bold("-73%")], 2340, { fill: "E8F5E9", color: "C00000" })
          ]}),
        ]
      }),

      new PageBreak(),

      // ===== 5. SIMPLIFICAÇÃO CONCEITUAL =====
      heading("5. Simplificação Conceitual — Blockchain é Necessário?", HeadingLevel.HEADING_1),

      para("A documentação atual descreve o Bifrost como uma \"blockchain privada\" com Proof-of-Authority, Merkle Trees, Epochs, Validators, e Oracle Pattern. Embora elegante conceitualmente, isso adiciona enorme complexidade para o que é, na essência, uma plataforma de processamento de pagamentos."),

      heading("5.1 Análise Custo-Benefício", HeadingLevel.HEADING_2),

      new Table({
        width: { size: CONTENT_W, type: WidthType.DXA },
        columnWidths: [2400, 3480, 3480],
        rows: [
          new TableRow({ children: [
            hCell("Conceito", 2400), hCell("Valor Real", 3480), hCell("Alternativa Simples", 3480)
          ]}),
          new TableRow({ children: [
            cell("Merkle Trees", 2400), cell("Verificação de inclusão de transação pelo SDK offline", 3480),
            cell("Hash chain simples (cada tx aponta para hash da anterior). 90% do benefício com 10% da complexidade.", 3480)
          ]}),
          new TableRow({ children: [
            cell("Proof-of-Authority", 2400, {fill:"F2F7FB"}), cell("Garantir que só Sidecars autorizados escrevam no ledger", 3480, {fill:"F2F7FB"}),
            cell("mTLS + RBAC no YugabyteDB. Já implementado pelo Svalinn.", 3480, {fill:"F2F7FB"})
          ]}),
          new TableRow({ children: [
            cell("Oracle Pattern", 2400), cell("Vanir injeta dados do mundo real na chain", 3480),
            cell("Vanir escreve no YugabyteDB com CDC (Debezium). Já é o que faz na prática.", 3480)
          ]}),
          new TableRow({ children: [
            cell("Micro-Blocks (1s)", 2400, {fill:"F2F7FB"}), cell("Agrupamento de transações para eficiência de Merkle proofs", 3480, {fill:"F2F7FB"}),
            cell("Batch writes com checksum. Mesma funcionalidade sem vocabulário de blockchain.", 3480, {fill:"F2F7FB"})
          ]}),
          new TableRow({ children: [
            cell("Epochs", 2400), cell("Rotação de validadores por janela temporal", 3480),
            cell("Certificate rotation (já feito pelo Svalinn/Cert-Manager).", 3480)
          ]}),
        ]
      }),

      heading("5.2 Recomendação", HeadingLevel.HEADING_2),
      para([bold("Opção A (Conservadora): "), normal("Manter os conceitos internos de blockchain, mas renomear na documentação para vocabulário de infraestrutura de dados: \"ledger\" em vez de \"blockchain\", \"batch\" em vez de \"micro-block\", \"authorized writer\" em vez de \"validator\".")]),
      para([bold("Opção B (Radical): "), normal("Remover a camada de blockchain (immuDB, Merkle trees, PoA) e usar YugabyteDB com ACID transactions + audit trail (append-only table). Mais simples, mesmo resultado prático para 99% dos casos de uso.")]),
      para([bold("Recomendação: "), italic("Opção A para curto prazo, avaliar Opção B conforme maturidade do produto.")]),

      new PageBreak(),

      // ===== 6. ROADMAP =====
      heading("6. Roadmap de Execução", HeadingLevel.HEADING_1),

      new Table({
        width: { size: CONTENT_W, type: WidthType.DXA },
        columnWidths: [1200, 4200, 1800, 2160],
        rows: [
          new TableRow({ children: [
            hCell("Fase", 1200), hCell("Ação", 4200), hCell("Esforço", 1800), hCell("Risco", 2160)
          ]}),
          new TableRow({ children: [
            cell([bold("Fase 1")], 1200), cell("Criar PLATFORM-ARCHITECTURE.md global unificado", 4200),
            cell("1-2 dias", 1800), cell([colored("Baixo", "008000")], 2160)
          ]}),
          new TableRow({ children: [
            cell([bold("Fase 2")], 1200, {fill:"F2F7FB"}), cell("Simplificar docs dos módulos (remover seções duplicadas, referenciar doc global)", 4200, {fill:"F2F7FB"}),
            cell("3-5 dias", 1800, {fill:"F2F7FB"}), cell([colored("Baixo", "008000")], 2160, {fill:"F2F7FB"})
          ]}),
          new TableRow({ children: [
            cell([bold("Fase 3")], 1200), cell("Fusão Mimir → Vanir (código + documentação)", 4200),
            cell("1-2 semanas", 1800), cell([colored("Médio", "D4A017")], 2160)
          ]}),
          new TableRow({ children: [
            cell([bold("Fase 4")], 1200, {fill:"F2F7FB"}), cell("Fusão Heimdall → Vanir (topology publisher)", 4200, {fill:"F2F7FB"}),
            cell("3-5 dias", 1800, {fill:"F2F7FB"}), cell([colored("Baixo", "008000")], 2160, {fill:"F2F7FB"})
          ]}),
          new TableRow({ children: [
            cell([bold("Fase 5")], 1200), cell("Simplificação interna do Yggdrasil (7 → 3 sub-componentes)", 4200),
            cell("2-3 semanas", 1800), cell([colored("Alto", "C00000")], 2160)
          ]}),
          new TableRow({ children: [
            cell([bold("Fase 6")], 1200, {fill:"F2F7FB"}), cell("Simplificação interna do Forseti (4 → 2 sub-componentes)", 4200, {fill:"F2F7FB"}),
            cell("1 semana", 1800, {fill:"F2F7FB"}), cell([colored("Médio", "D4A017")], 2160, {fill:"F2F7FB"})
          ]}),
          new TableRow({ children: [
            cell([bold("Fase 7")], 1200), cell("Renomeação de conceitos blockchain (Opção A)", 4200),
            cell("2-3 dias", 1800), cell([colored("Baixo", "008000")], 2160)
          ]}),
        ]
      }),

      para({ spacing: { before: 240 } }),
      para([bold("Tempo total estimado: "), normal("5-7 semanas para execução completa (Fases 1-7)")]),
      para([bold("Quick wins (Fases 1-2): "), normal("Podem ser feitas imediatamente, sem impacto em código, gerando ~50% da redução documental.")]),

      new PageBreak(),

      // ===== 7. WHAT NOT TO SIMPLIFY =====
      heading("7. O Que NÃO Simplificar", HeadingLevel.HEADING_1),

      para("Para manter a robustez, os seguintes elementos devem ser preservados intactos:"),

      new Paragraph({ numbering: { reference: "numbers3", level: 0 }, spacing: { after: 100 },
        children: [bold("Separação Huginn / Yggdrasil: "), normal("Compute e Data são domínios fundamentalmente diferentes. Manter separados.")] }),
      new Paragraph({ numbering: { reference: "numbers3", level: 0 }, spacing: { after: 100 },
        children: [bold("Separação Sindri / Brokkr: "), normal("Global vs Local infrastructure é uma separação natural do Kubernetes Operator Pattern.")] }),
      new Paragraph({ numbering: { reference: "numbers3", level: 0 }, spacing: { after: 100 },
        children: [bold("Svalinn isolado: "), normal("Segurança e PKI devem estar em módulo independente. Nunca fundir com outros serviços.")] }),
      new Paragraph({ numbering: { reference: "numbers3", level: 0 }, spacing: { after: 100 },
        children: [bold("Yggdrasil Sidecar: "), normal("O padrão sidecar é essencial para isolamento de dados e SiP (Stand-in Processing).")] }),
      new Paragraph({ numbering: { reference: "numbers3", level: 0 }, spacing: { after: 100 },
        children: [bold("Arquitetura Celular: "), normal("O conceito de Stamps e Cells é fundamental para o blast radius e escalabilidade.")] }),
      new Paragraph({ numbering: { reference: "numbers3", level: 0 }, spacing: { after: 100 },
        children: [bold("Forseti off-path: "), normal("Settlement fora do hot path é arquiteturalmente correto. Manter separação Hot/Warm/Cold.")] }),
      new Paragraph({ numbering: { reference: "numbers3", level: 0 }, spacing: { after: 100 },
        children: [bold("Contratos Protobuf e interfaces gRPC: "), normal("Os contratos de interface entre módulos são bem definidos e devem ser preservados.")] }),
      new Paragraph({ numbering: { reference: "numbers3", level: 0 }, spacing: { after: 100 },
        children: [bold("ADRs: "), normal("As decisões arquiteturais registradas são valiosas — apenas centralizá-las num diretório único.")] }),

      para({ spacing: { before: 240 } }),
      para([italic("Este documento foi gerado com base na análise dos ARCHITECTURE-OVERVIEW.md de todos os 11 módulos do Bifrost Platform (v3.0.0). Nenhum código-fonte foi analisado — apenas documentação arquitetural.")]),
    ]
  }]
});

Packer.toBuffer(doc).then(buffer => {
  fs.writeFileSync("/sessions/awesome-amazing-archimedes/mnt/bifrost/bifrost-simplification-plan.docx", buffer);
  console.log("Document created successfully!");
});
