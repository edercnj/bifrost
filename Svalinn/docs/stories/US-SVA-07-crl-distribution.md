# História de Usuário: Distribuição de CRL (Heimdall Integration)

**ID:** US-SVA-07
**TYPE:** Feature
**Epic:** Revocation & Governance
**Componente:** `svalinn-crl-distributor`

---

## Descrição

Como **Sidecar Yggdrasil**,
Eu quero **ter acesso a uma lista atualizada de certificados revogados (CRL)**,
Para que **eu possa rejeitar conexões de dispositivos comprometidos na borda**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Geração da CRL

**Dado** que existem novos certificados revogados
**Quando** o job `svalinn-crl-distributor` roda (ex: a cada 5 min)
**Então** ele deve gerar um arquivo `.crl` assinado pela CA
**E** publicar este arquivo no Heimdall (ou CDN)

### Cenário 2: Consumo na Borda

**Dado** que uma nova CRL foi publicada
**Quando** o Sidecar tenta validar uma conexão
**Então** ele deve usar a versão mais recente da CRL (respeitando cache TTL)

### Cenário: Observabilidade

**Dado** que a CRL é gerada
**Então** logs devem registrar o tamanho e a versão da CRL
**E** métricas de sucesso de upload para CDN devem ser monitoradas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Formato:** X.509 CRL v2 (RFC 5280).
2.  **Distribuição:** Upload para Object Storage/CDN ou endpoint público no Heimdall.
3.  **Performance:** O arquivo deve ser otimizado (apenas seriais não expirados).

---

## Dependências

- Heimdall ou CDN configurada.

## Referências

- [ADR-SVALINN-08] Governança e Revogação
