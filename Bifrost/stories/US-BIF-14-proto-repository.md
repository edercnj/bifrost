# História de Usuário: Repositório Central de Contratos (bifrost-proto)

**ID:** US-BIF-14
**TYPE:** Feature
**Epic:** Developer Experience
**Componente:** `bifrost-proto`

---

## Descrição

Como **Arquiteto de Solução**,
Eu quero **um repositório centralizado para todos os arquivos `.proto`**,
Para que **eu garanta compatibilidade entre serviços e gere SDKs automaticamente**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Linting de Contrato

**Dado** que submeto um PR com uma mudança que quebra compatibilidade (ex: renumeração de campo)
**Quando** o CI roda (`buf lint`, `buf breaking`)
**Então** ele deve falhar e bloquear o merge

### Cenário 2: Geração de Stubs

**Dado** um contrato aprovado na `main`
**Quando** a release é criada
**Então** o pipeline deve gerar bibliotecas Go, Node.js e Kotlin
**E** publicá-las nos respectivos package managers (Go Proxy, NPM, Maven)

### Cenário: Observabilidade

**Dado** que o CI do repositório roda
**Então** relatórios de quebra de compatibilidade (Breaking Changes) devem ser gerados como artefatos
**E** logs de linting devem ser acessíveis no histórico do build

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Ferramenta:** Buf (buf.build) ou Protoc manual.
2.  **Estrutura:** Pastas por domínio (`payment/v1`, `topology/v1`).
3.  **Versionamento:** SemVer.

---

## Dependências

- CI/CD (US-BIF-13).

## Referências

- [Bifrost.md] Seção 8 - Especificações de Interfaces
