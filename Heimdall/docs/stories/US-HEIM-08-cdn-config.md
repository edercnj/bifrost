# História de Usuário: Configuração de CDN e Purge

**ID:** US-HEIM-08
**TYPE:** Feature
**Epic:** Operations & Analytics
**Componente:** `Infrastructure (Terraform) / heimdall-publisher`

---

## Descrição

Como **SRE**,
Eu quero **configurar as regras de cache na CDN e permitir purga programática**,
Para que **os mapas de topologia sejam cacheados agressivamente na borda, mas atualizados instantaneamente quando necessário**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Regras de Page Rules

**Dado** que o Terraform é aplicado
**Então** a rota `/topology/*.json` deve ter `Cache-Level: Cache Everything`
**E** `Edge-Cache-TTL: 1 month` (invalidação explícita)

### Cenário 2: Purge Automático

**Dado** que o Heimdall Publisher gerou um novo mapa para o Merchant M-123
**Quando** ele faz upload para o Object Storage (MinIO)
**Então** ele deve chamar a API da CDN (ex: Cloudflare) para purgar a URL específica `/topology/M-123.json`

### Cenário: Observabilidade

**Dado** que a configuração da CDN é aplicada
**Então** logs do Terraform devem confirmar a aplicação das regras
**E** métricas de Cache Hit Ratio na CDN devem ser monitoradas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Provider:** Cloudflare ou AWS CloudFront.
2.  **Segurança:** Token de API da CDN armazenado no Vault.

---

## Dependências

- Conta na CDN.
- Dev/CI: uploads ao Object Storage devem usar **LocalStack** (mock S3) conforme [ADR-BIFROST-23]; ações de CDN podem ser simuladas ou noop.

## Referências

- [ADR-HEIMDALL-02] Arquitetura Híbrida (CDN)
