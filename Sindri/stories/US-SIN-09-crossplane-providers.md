# História de Usuário: Gestão de Providers Crossplane

**ID:** US-SIN-09
**TYPE:** Feature
**Epic:** Infrastructure Management & Governance
**Componente:** `sindri-operator`

---

## Descrição

Como **Engenheiro de Plataforma**,
Eu quero **instalar e configurar Providers do Crossplane (AWS, GCP, Azure)**,
Para que **o Sindri possa provisionar recursos em múltiplas nuvens de forma transparente**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Instalação de Provider

**Dado** que preciso suportar AWS
**Quando** aplico o manifesto `Provider` do Crossplane
**Então** o controller da AWS deve subir e ficar `Healthy`

### Cenário 2: Configuração de Credenciais

**Dado** uma Service Account na AWS
**Quando** crio o `ProviderConfig` com as credenciais (referenciando um Secret)
**Então** o Crossplane deve conseguir autenticar na AWS para criar VPCs

### Cenário: Observabilidade

**Dado** que um provider é instalado
**Então** logs devem confirmar a instalação e autenticação
**E** métricas de saúde do provider devem ser monitoradas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Ferramenta:** Crossplane.
2.  **Segurança:** Usar IRSA (IAM Roles for Service Accounts) em vez de chaves estáticas sempre que possível.

---

## Dependências

- Cluster de Management onde o Sindri roda.
- Dev/CI: LocalStack pode ser usado apenas para testes de SDK/provider e lint (mock AWS) conforme [ADR-BIFROST-23]; não substitui autenticação em cloud real para criação de recursos.

## Referências

- [Sindri.md] Seção 2 - Stack Tecnológico
