# Bifrost

**Bifrost** é uma plataforma global de **Payments-as-Infrastructure**, multicloud e desenhada para resiliência extrema via **Arquitetura Celular**. Cada Cell é isolada e escalável, com computação levada para a borda e dados permanecendo no domicílio de origem.

## Visão Rápida da Plataforma

- **Edge-first:** roteamento no cliente (**Muninn SDK**) guiado por mapas assinados do **Heimdall**; elimina balanceadores centrais e reduz latência do primeiro salto.
- **Locality-aware:** computação vai até onde o dado mora; aderência nativa a residência de dados (GDPR/LGPD) e latência sub-200ms.
- **Sobrevivência autônoma:** modo Stand-in Processing (SiP) e event sourcing garantem operação offline/particionada.
- **Infra orgânica:** **Sindri** forja novos clusters (Stamps) e **Brokkr** clona/gerencia Cells lógicas dentro de cada Stamp.

## Componentes (Domínios Autônomos)

A implementação segue uma organização onde cada componente é um "mundo" autônomo na raiz do repositório, contendo seu próprio código, infraestrutura e documentação:

| Componente   | Função      | Resumo                                                                                       |
| :----------- | :---------- | :------------------------------------------------------------------------------------------- |
| `Bifrost/`   | Plataforma  | Agregador global: documentação core, templates, infraestrutura compartilhada e landing page. |
| `Huginn/`    | Compute     | Orquestrador stateless de transações (o “cérebro”).                                          |
| `Muninn/`    | Edge SDK    | Cliente inteligente (POS/dispositivo) com CSLB e validações locais.                          |
| `Yggdrasil/` | Data Mesh   | Sidecar/Proxy de dados: cache, mTLS, journal e roteamento SiP.                               |
| `Heimdall/`  | Discovery   | Publica mapas de topologia assinados e distribuídos via CDN.                                 |
| `Svalinn/`   | Segurança   | PKI global (mTLS universal, rotação e perfis de certificados).                               |
| `Sindri/`    | Grand Forge | Provisiona Stamps multicloud quando a capacidade regional esgota.                            |
| `Brokkr/`    | Local Forge | Operator local que cria/gerencia Cells dentro de cada Stamp.                                 |
| `Vanir/`     | Master Data | Fonte única de verdade para Merchants, Devices e regras de placement.                        |

> Pipelines em `.github/workflows/ci-*.yml` monitoram cada pasta raiz (push/PR em `main` e `develop`).

## Estrutura de Diretórios

O repositório foi reorganizado para garantir que cada sistema seja autocontido.

### Estrutura Padrão de Componente

Cada pasta de domínio (ex: `Brokkr/`, `Huginn/`) segue estritamente este layout:

- `docs/`: Documentação de arquitetura, ADRs e manuais técnicos.
- `stories/`: Histórias de usuário e Backlog funcional.
- `src/`: Código fonte da aplicação (Backend, Frontend ou Mobile).
- `infra/`: Código de infraestrutura específico (Terraform, Helm Charts, Dockerfiles).

**Regra de Ouro:**

- Elementos de infraestrutura de um sistema **DEVEM** estar em `<Componente>/infra/`.
- Elementos de código fonte **DEVEM** estar em `<Componente>/src/`.

### O Componente Global (`Bifrost/`)

Tudo que é compartilhado, global ou transversal reside na pasta `Bifrost/`:

- `Bifrost/docs/`: Arquitetura Global (`Bifrost.md`), Cyber Security, Templates e Melhorias (IMPs).
- `Bifrost/infra/`: Módulos Terraform reutilizáveis e definições de ambiente de desenvolvimento.
- `Bifrost/stories/`: Roadmap global e épicos transversais.
- `Bifrost/src/`: Código fonte compartilhado ou Landing Pages globais.

### Outras Pastas de Raiz

- `agents/`: Personas e playbooks para agentes de IA.
- `.github/`: Workflows de CI/CD.

## Estado do Código (scaffold)

- `Bifrost/src/bifrost-landing/`: landing estática inicial.
- `Bifrost/infra/terraform/modules/`: módulos placeholder com variáveis padrão.
- `[Componente]/infra/`: Infraestrutura específica pronta para evolução independente.

## Biblioteca de Documentação

- **Arquitetura (`[Componente]/docs/`):** cada domínio tem um SAD (ex.: `Brokkr/docs/Brokkr.md`), catálogo de ADRs (`Brokkr/docs/ADR/`) e Service Maps.
- **Histórias (`[Componente]/stories/`):** backlog funcional e planos por domínio (`PLAN.md` + histórias US-\*).
- **Global (`Bifrost/docs/`):** Arquitetura da Plataforma (`Bifrost.md`), Cyber Security (Threat Model, MITRE), e Templates.

## ADRs e Histórias-chave (Exemplos Atualizados)

- `Bifrost/docs/ADR/ADR-BIFROST-07.md`: Estratégia "Everything on Kubernetes".
- `Bifrost/stories/US-BIF-01-vpc-provisioning.md`: Provisão de VPC base.
- `Brokkr/docs/ADR/ADR-BROKKR-09-cell-crd.md`: Definição do CRD de Célula.
- `Heimdall/docs/Heimdall.md`: Detalhamento do serviço de Discovery.

## Fluxo de Desenvolvimento

- **Landing estática:** `Bifrost/src/bifrost-landing/`.
- **Infra Terraform:** Módulos em `Bifrost/infra/terraform/modules` e implementações reais em `[Componente]/infra`.
- **Terratest:** Testes de infraestrutura localizados junto aos módulos.

## Convenções de Engenharia

- HTML/CSS/JS com indentação 2 espaços.
- Terraform sempre formatado (`terraform fmt -recursive`).
- Go tests em `package test`, `t.Parallel()`.
- Commits no padrão conventional commits (`feat:`, `fix(scope):`, `refactor:`).
- Segurança: nunca versionar credenciais.
