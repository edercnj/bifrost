# História de Usuário: Versionamento e Arquivamento de Mapas

**ID:** US-HEIM-10
**TYPE:** Feature
**Epic:** Operations & Analytics
**Componente:** `heimdall-publisher`

---

## Descrição

Como **Auditor**,
Eu quero **ter um histórico de todas as versões de topologia geradas**,
Para que **eu possa investigar incidentes de roteamento no passado**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Versionamento no Object Storage

**Dado** que gero um novo mapa para M-123
**Quando** salvo no Object Storage
**Então** devo salvar também uma cópia em `/archive/M-123/{timestamp}.json`
**E** habilitar o Object Versioning no bucket principal

### Cenário 2: Lifecycle Policy

**Dado** arquivos antigos no arquivo
**Quando** eles completam 1 ano
**Então** devem ser movidos para Cold Storage para economizar custos

### Cenário: Observabilidade

**Dado** que o arquivamento é executado
**Então** logs devem confirmar o sucesso da cópia
**E** métricas de objetos arquivados devem ser incrementadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Storage:** MinIO Bucket Policies.
2.  **Formato:** Manter a assinatura criptográfica junto com o arquivo.

---

## Dependências

- MinIO (US-BIF-06).

## Referências

- [Heimdall.md] Seção 6.2 - Auditoria
