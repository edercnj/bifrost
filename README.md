# Bifrost

**Bifrost** é uma plataforma global de **Payments-as-Infrastructure**, multicloud e desenhada para resiliência extrema via **Arquitetura Celular**. Cada célula (UBC) é isolada e escalável, com computação levada para a borda e dados permanecendo no domicílio de origem.

## Visão Rápida da Plataforma

- **Edge-first:** roteamento no cliente (**Muninn SDK**) guiado por mapas assinados do **Heimdall**; elimina balanceadores centrais e reduz latência do primeiro salto.
- **Locality-aware:** computação vai até onde o dado mora; aderência nativa a residência de dados (GDPR/LGPD) e latência sub-200ms.
- **Sobrevivência autônoma:** modo Stand-in Processing (SiP) e event sourcing garantem operação offline/particionada.
- **Infra orgânica:** **Sindri** forja novos clusters (Stamps) e **Brokkr** clona/gerencia células lógicas dentro de cada Stamp.

## Componentes (Nine Worlds em `src/`)

As pastas já existem como placeholders para o código das nove frentes; a implementação está documentada em `docs/architecture/*`.

| Componente      | Função      | Resumo                                                                  |
| :-------------- | :---------- | :---------------------------------------------------------------------- |
| `src/Bifrost`   | Plataforma  | Agregador geral: ponte entre o mundo físico e o digital dos pagamentos. |
| `src/Huginn`    | Compute     | Orquestrador stateless de transações (o “cérebro”).                     |
| `src/Muninn`    | Edge SDK    | Cliente inteligente (POS/dispositivo) com CSLB e validações locais.     |
| `src/Yggdrasil` | Data Mesh   | Sidecar/Proxy de dados: cache, mTLS, journal e roteamento SiP.          |
| `src/Heimdall`  | Discovery   | Publica mapas de topologia assinados e distribuídos via CDN.            |
| `src/Svalinn`   | Segurança   | PKI global (mTLS universal, rotação e perfis de certificados).          |
| `src/Sindri`    | Grand Forge | Provisiona Stamps multicloud quando a capacidade regional esgota.       |
| `src/Brokkr`    | Local Forge | Operator local que cria/gerencia Células (UBCs) dentro de cada Stamp.   |
| `src/Vanir`     | Master Data | Fonte única de verdade para Merchants, Devices e regras de placement.   |

> Pipelines em `.github/workflows/ci-*.yml` monitoram cada pasta acima (push/PR em `main` e `develop`) e hoje apenas listam arquivos como smoke check inicial.

## Layout do Repositório

- `docs/`: biblioteca principal (arquitetura, cyber, melhorias, histórias e templates).  
- `docs/environments/`: visão geral de ambientes e guia de desenvolvimento local.  
- `agents/`: personas e playbooks de comandos para agentes/automatizações.  
- `prompts/`: modelos de prompts prontos para novos fluxos de IA.  
- `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`: instruções operacionais para agentes.  
- `.github/workflows/`: CI stub para cada componente.  
- `src/`: placeholders dos serviços (ver tabela acima).

## Estado do Código (scaffold)

- `src/bifrost-landing/`: landing estática inicial (HTML/CSS/JS vanilla) com resumo dos pilares; pronta para evoluir sem bundler.
- `infra/terraform/modules/network`: módulo placeholder com variáveis padrão e saída `module_ready` para manter pipelines verdes.
- `infra/terraform/modules/k8s_stamp`: módulo placeholder para Stamp Kubernetes, com variáveis e saída `module_ready`.
- `infra/terraform/envs/dev`: ambiente de exemplo que referencia os módulos acima; pronto para receber provedores/backends reais.
- `infra/local/docker-compose.yml`: stack local com LocalStack, MinIO, RabbitMQ, Keycloak e YugabyteDB para desenvolvimento offline.
- `tests/infra/network/`: módulo Go (1.22) com teste `t.Skip` para o caso `TestK8sStampModuleValidate`; README orienta próximos passos.

## Biblioteca de Documentação

- **Arquitetura (`docs/architecture/<Componente>/`):** cada domínio tem um SAD (ex.: `docs/architecture/Bifrost/Bifrost.md` versão 2.2.0), catálogo de ADRs numeradas e Service Maps. Use os arquivos `golden-template-*` como referência para novos documentos.
- **Histórias (`docs/stories/`):** backlog funcional e planos por domínio (`PLAN.md` + histórias US-\*). Inclui `GLOBAL_ROADMAP.md` agregando a visão macro.
- **Cyber (`docs/cyber/`):** Threat Model completo (STRIDE + PCI), Risk Register, MITRE Matrix e Security Checklist que guiam controles como mTLS, pinning e WORM logging.
- **Melhorias (`docs/improvements/`):** propostas estruturadas (IMP-01 Arquitetura, IMP-02 Segurança) com estado e motivação.
- **Templates (`docs/templates/`):** golden templates para backend (Go/APIs/observabilidade), infraestrutura (Terraform/K8s/IaC) e frontend.

## ADRs e Histórias-chave

- `docs/architecture/Bifrost/ADR/ADR-BIFROST-04.md`: YugabyteDB como banco distribuído padrão para dados transacionais e metadados globais.
- `docs/architecture/Bifrost/ADR/ADR-BIFROST-06.md`: Alinhamento de Event Sourcing com storage LSM para maximizar throughput de escrita.
- `docs/architecture/Bifrost/ADR/ADR-BIFROST-07.md`: Estratégia "Everything on Kubernetes", incluindo cargas stateful.
- `docs/architecture/Bifrost/ADR/ADR-BIFROST-09.md`: Edge-first com Muninn/Heimdall eliminando balanceadores centrais.
- `docs/architecture/Bifrost/ADR/ADR-BIFROST-23.md`: Uso de LocalStack em dev/CI para simular serviços AWS.
- `docs/stories/Bifrost/US-BIF-01-vpc-provisioning.md`: Provisão de VPC base para um Stamp.
- `docs/stories/Bifrost/US-BIF-02-k8s-stamp.md`: Criação do Stamp Kubernetes padrão com isolamento regional.
- `docs/stories/Bifrost/US-BIF-07-vault-setup.md`: Setup do Vault para segredos, emissão e políticas.
- `docs/stories/Bifrost/US-BIF-09-keycloak-idp.md`: Identidade e SSO centralizado com Keycloak.
- `docs/stories/Bifrost/US-BIF-10-observability-stack.md`: Stack de observabilidade para métricas, logs e traces do Bifrost.

## Fluxo de Desenvolvimento e Comandos

Diretrizes consolidadas em `AGENTS.md` (use como fonte da verdade):

- **Landing estática:** prevista em `src/bifrost-landing/`; para pré-visualizar use `python3 -m http.server 8000` a partir da pasta e abra `http://localhost:8000`.
- **Infra Terraform:** módulos esperados em `infra/terraform/modules/{network,k8s_stamp}` e ambiente de exemplo em `infra/terraform/envs/dev/`; valide com `terraform -chdir=... validate`.
- **Terratest:** suíte Go em `tests/infra/network/`; teste seguro (somente validate) via `go test -run TestK8sStampModuleValidate -count=1`; teste completo (provisiona cloud) via `go test ./...` com credenciais AWS.

## Convenções de Engenharia

- HTML/CSS/JS com indentação 2 espaços, JS com aspas simples e sem ponto e vírgula; reutilize variáveis CSS (`--bg-*`, `--accent-*`).
- Terraform sempre formatado (`terraform fmt -recursive`); nomes snake_case e tags mínimas `environment`, `bounded_context`, `service_name`.
- Go tests em `package test`, `t.Parallel()` quando seguro, padrão table-driven e `assert/require`; `gofmt` obrigatório.
- Commits no padrão conventional commits (`feat:`, `fix(scope):`, `refactor:`) com escopos curtos (`infra`, `landing`, `tests`); PRs devem listar contexto, mudanças, testes rodados e evidências (plan/validate, screenshots).
- Segurança: nunca versionar credenciais, `.terraform` ou estados; preferir env vars/`tfvars` externos; confirme conta/região antes de rodar Terratest live e deixe o `terraform destroy` completar.

## Primeiros Passos para Novos Colaboradores

- Leia `docs/architecture/Bifrost/Bifrost.md` para entender pilares, stack (Kubernetes, Go 1.22, gRPC/Protobuf, YugabyteDB, Dragonfly, Keycloak, RabbitMQ) e decisões-chave (Edge-first, CQRS/Event Sourcing, SiP).
- Consulte o Service Map e o ADR catalog de cada domínio em `docs/architecture/<Componente>/` antes de sugerir mudanças.
- Use as histórias em `docs/stories/<Domínio>/` para alinhar backlog e critérios de aceite; `docs/cyber/*` para garantir conformidade de segurança.
- Veja `docs/environments/overview.md` para o mapa de ambientes (Local, Dev, Staging, Prod) e `docs/environments/local-dev.md` para o setup padronizado (compose, comandos e endpoints).
