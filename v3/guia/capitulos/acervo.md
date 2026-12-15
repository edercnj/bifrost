# De onde veio cada decisão

A leitura deste guia começa pelas regras esclarecidas em 15/12/2026. O material abaixo preserva o contexto histórico, inclusive as contradições. Para decidir o que implementar, combine o capítulo correspondente com o [registro de divergências](../decisoes.html) e a [análise da biblioteca](../biblioteca.html).

## Especificações por funcionalidade

- [SPEC-001 · Ambiente de Desenvolvimento Local (Stamp-in-a-Box)](../SPEC-001.html)
- [SPEC-002 · Golden Templates e Padrões de Engenharia](../SPEC-002.html)
- [SPEC-003 · Fundação IaC Multi-Cloud (Terraform-First)](../SPEC-003.html)
- [SPEC-004 · Baseline de Segurança da Plataforma (Threat Model Consolidado)](../SPEC-004.html)
- [SPEC-010 · b8583 — Engine Core de Parsing/Packing ISO 8583](../SPEC-010.html)
- [SPEC-011 · b8583 — Dialetos Configuráveis, MTI Multi-Versão e Utilitários](../SPEC-011.html)
- [SPEC-012 · b8583 — Dialeto Cielo (TEF Dedicado)](../SPEC-012.html)
- [SPEC-020 · Simulador — Infraestrutura Socket TCP e Echo Test (1804)](../SPEC-020.html)
- [SPEC-021 · Simulador — Vendas Financeiras 1200 (Débito, Crédito, Parcelado)](../SPEC-021.html)
- [SPEC-022 · Simulador — Cancelamento/Desfazimento (1420) e Pré-Autorização/Captura (1100/1200)](../SPEC-022.html)
- [SPEC-023 · Simulador — Cadastro de Estabelecimentos/Terminais e Regras de Comportamento](../SPEC-023.html)
- [SPEC-024 · Simulador — Produtos Especiais (Transporte, Voucher, Sub-Adquirência)](../SPEC-024.html)
- [SPEC-030 · Svalinn — Componentes Internos de PKI (Issuer, CRL, Políticas)](../SPEC-030.html)
- [SPEC-031 · Vanir — Onboarding de Merchants (PJ/PF) com Validação Receita Federal](../SPEC-031.html)
- [SPEC-032 · Vanir — Cargas de Dados Mestre EMV/BIN/MCC](../SPEC-032.html)
- [SPEC-033 · Sindri/Brokkr — CRDs e Máquinas de Estado de Provisionamento](../SPEC-033.html)
- [SPEC-034 · BFF (bifrost-api) e Portal Operacional](../SPEC-034.html)
- [SPEC-035 · Evacuação de Stamp (ReHome / Disaster Recovery)](../SPEC-035.html)
- [SPEC-040 · Huginn — Homologação contra o Simulador (Adquirente de Teste)](../SPEC-040.html)
- [SPEC-041 · Huginn — Pré-Autorização e Captura](../SPEC-041.html)
- [SPEC-042 · Huginn — Produtos Transporte, Voucher e Sub-Adquirência](../SPEC-042.html)
- [SPEC-043 · Módulo de Liquidação e Conciliação (Reporting Plane)](../SPEC-043.html)
- [SPEC-044 · Gestão de Dialetos e Parâmetros de Adquirentes](../SPEC-044.html)

## Base de arquitetura e desenhos

[Galeria e documentos de origem](../acervo.html)

## Mapa de procedência

- [Bifrost em 6fb9104](https://github.com/edercnj/bifrost/tree/6fb9104360141f11dcf22770274e3ec40120e717) · V2 e V3 lidas de `origin/main`, conferida com o remoto. O checkout `bifrost-old` estava em `72ef990`. A V1 preserva histórias de protocolos, operações e modelos antigos. O [índice original](../base-v3.html) documenta a migração. A pasta atual V3 reúne uma leitura nova, independente.
- **b8583** · código da revisão remota `2652ee8` compilado fora da árvore de trabalho. [Experimento e resultado](../biblioteca.html). **authorizer-simulator** · leitura local em `0d89878`, principalmente `src/main/java/com/bifrost/simulator/adapter/inbound/socket/IsoMessageHandler.java` e portas de entrada. O README tinha edição local. O simulador não foi executado.
- **svalinn** · documentação local em `767ff36`, mapa de dez funcionalidades em `docs/specs` e visão em `docs/ARCHITECTURE-OVERVIEW.md`. **huggin** · pasta local sem implementação visível além da configuração de assistência. O serviço é grafado Huginn no acervo.
- **Norma e parceiros** · [oito arquivos fornecidos](../iso.html), mapa de bits e matriz da Cielo já existentes, [fontes da EMVCo](../emv.html). Os originais comprados não foram copiados para este pacote. Os links históricos externos exigem acesso à respectiva fonte.
- **Forge** · formulários de trabalho do clone local em `a8068c9577` e análise histórica em `53fb54ca9`. Nenhuma validação de importação, execução de missão ou alteração do Forge.

Esta edição exibe o corpo dos documentos técnicos selecionados com tabelas, navegação e desenhos renderizados. Metadados, arquivos de referência, modelos e versões legadas completas podem ser conferidos na revisão de origem vinculada em cada página. Os exemplos antigos são material de consulta. Não são instruções para executar mudanças.
