# História de Usuário: API de Gestão de Emergência (Rebuild/Purge)

**ID:** US-HEIM-05
**TYPE:** Feature
**Epic:** Resilience & Fallback
**Componente:** `heimdall-api`

---

## Descrição

Como **Operador SRE**,
Eu quero **forçar a regeneração de mapas ou invalidar cache manualmente**,
Para que **eu possa corrigir problemas de corrupção ou rotas presas rapidamente**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Rebuild Forçado

**Dado** que o mapa do Merchant "M-100" está corrompido ou desatualizado
**Quando** executo `POST /publisher/rebuild { merchant_id: "M-100" }`
**Então** o sistema deve ignorar o cache interno, regenerar o JSON e republicar

### Cenário 2: Purge Regional

**Dado** que uma região inteira da CDN está servindo conteúdo velho
**Quando** executo `POST /publisher/purge { region: "br" }`
**Então** o sistema deve enviar comando de Purge All (Tag Purge) para a CDN naquela região

### Cenário: Observabilidade

**Dado** que a API de gestão é acionada
**Então** audit logs devem registrar o usuário e a operação
**E** métricas de sucesso/falha da operação de emergência devem ser geradas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Segurança:** Autenticação mTLS e RBAC estrito (apenas Admins).
2.  **Audit:** Logar quem executou o comando e o motivo.

---

## Dependências

- Acesso à API do Publisher e CDN.

## Referências

- [ADR-HEIMDALL-10] Comandos de Emergência
