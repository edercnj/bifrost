# História de Usuário: Discovery e Validação de Topologia

**ID:** US-MUN-01
**TYPE:** Feature
**Epic:** Connectivity & Routing
**Componente:** `muninn-sdk`

---

## Descrição

Como **Muninn SDK**,
Eu quero **baixar o mapa de topologia mais recente do Heimdall e validar sua autenticidade**,
Para que **eu saiba quais servidores (Cells) estão disponíveis sem risco de redirecionamento malicioso**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Download e Validação com Sucesso

**Dado** que o SDK inicializa
**Quando** ele faz GET no endpoint da CDN (`cdn.bifrost.io/topology/M123.json`)
**E** a resposta é 200 OK
**Então** o SDK deve verificar a assinatura digital (`integrity.signature`) usando a chave pública embarcada
**E** se válida, persistir o mapa no cache local

### Cenário 2: Assinatura Inválida

**Dado** que o mapa baixado foi alterado (Man-in-the-Middle)
**Quando** o SDK verifica a assinatura
**Então** a validação deve falhar
**E** o SDK deve descartar o mapa e tentar o fallback (Seed Nodes) ou entrar em Panic Mode

### Cenário: Observabilidade

**Dado** que o mapa é baixado
**Então** métricas de sucesso/falha de validação de assinatura devem ser enviadas (via Telemetry)
**E** logs locais devem registrar a versão do mapa

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Criptografia:** ECDSA P-256 (SHA-256) para verificação de assinatura.
2.  **Cache:** Armazenar localmente (SQLite/File) para boot offline.
3.  **ADR Compliance:** Seguir `ADR-MUNINN-04` (Validação de Topologia).

---

## Dependências

- Chave Pública do Heimdall embarcada no binário do SDK.
- CDN acessível.

## Referências

- [ADR-MUNINN-03] Uso de Heimdall e CSLB
- [ADR-MUNINN-04] Validação de Topologia
