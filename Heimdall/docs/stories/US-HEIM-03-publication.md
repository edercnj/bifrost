# História de Usuário: Publicação em CDN e Object Storage

**ID:** US-HEIM-03
**TYPE:** Feature
**Epic:** Core Topology Publishing
**Componente:** `heimdall-publisher`

---

## Descrição

Como **Heimdall Publisher**,
Eu quero **fazer upload do mapa assinado para o Object Storage e invalidar o cache da CDN**,
Para que **a nova rota esteja disponível globalmente em segundos**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Upload para Origem

**Dado** um mapa JSON assinado para "M-100"
**Quando** o Publisher faz PUT no MinIO (Bucket `topology`)
**Então** o arquivo deve ser persistido com sucesso

### Cenário 2: Purge de Cache

**Dado** que o upload finalizou
**Quando** o Publisher chama a API da Cloudflare
**Então** a URL `/topology/br/M-100.json` deve ser invalidada (Purge)
**E** a próxima requisição do cliente deve buscar o novo arquivo na origem

### Cenário: Observabilidade

**Dado** que o mapa é publicado
**Então** métricas de sucesso de upload para S3 e Purge CDN devem ser coletadas
**E** logs devem registrar a versão publicada

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Storage:** Compatível com Object Storage (MinIO/AWS S3).
2.  **CDN:** Integração com API de Purge (Cloudflare/CloudFront).
3.  **Resiliência:** Retry com backoff em caso de falha na API da CDN.

---

## Dependências

- Credenciais de S3 e CDN configuradas.

## Referências

- [ADR-HEIMDALL-02] Arquitetura Híbrida
- [ADR-BIFROST-23] Uso de LocalStack para execução local/CI de operações S3
