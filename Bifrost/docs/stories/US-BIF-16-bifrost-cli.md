# História de Usuário: Bifrost CLI Tool

**ID:** US-BIF-16
**TYPE:** Feature
**Epic:** Global Services & Backoffice
**Componente:** `bifrost-cli`

---

## Descrição

Como **Operador de Plataforma**,
Eu quero **uma ferramenta de linha de comando (`bifrostctl`)**,
Para que **eu possa interagir com as APIs do Sindri, Heimdall e Svalinn de forma scriptável**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Listagem de Stamps

**Dado** que estou autenticado
**Quando** executo `bifrostctl get stamps --region sa-east-1`
**Então** devo ver uma tabela com os clusters ativos e sua capacidade

### Cenário 2: Rotação de Chaves de Emergência

**Dado** um incidente de segurança
**Quando** executo `bifrostctl rotate-keys --merchant M-123 --force`
**Então** o comando deve invocar a API do Svalinn para revogar o certificado atual e forçar renovação

### Cenário: Observabilidade

**Dado** que executo um comando
**Então** logs de debug devem estar disponíveis com flag `--verbose`
**E** o tempo de execução do comando deve ser registrado

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Linguagem:** Go (Cobra Framework).
2.  **Auth:** Integração com Keycloak (Device Flow ou Client Credentials).
3.  **Distribuição:** Homebrew Tap e `.deb`/`.rpm`.

---

## Dependências

- APIs do Sindri e Svalinn disponíveis.

## Referências

- [Bifrost_Service_Map.md] Seção 2 - Serviços e Sidecars
