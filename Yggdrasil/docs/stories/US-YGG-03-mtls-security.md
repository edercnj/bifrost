# História de Usuário: Segurança Zero-Trust (mTLS) Local

**ID:** US-YGG-03
**TYPE:** Feature
**Epic:** Core Data Plane & Connectivity
**Componente:** `yggdrasil-sidecar`

---

## Descrição

Como **Engenheiro de Segurança**,
Eu quero **que a comunicação entre Huginn e Sidecar seja autenticada via mTLS**,
Para que **apenas a aplicação legítima no mesmo Pod possa acessar os dados do Tenant**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Handshake mTLS Bem-sucedido

**Dado** que o Huginn possui um certificado SVID válido (SPIFFE ID: `spiffe://bifrost/ns/huginn/sa/default`)
**E** o Sidecar possui seu próprio SVID
**Quando** o Huginn inicia uma conexão gRPC
**Então** o Sidecar deve validar a cadeia de confiança do certificado do cliente
**E** permitir a conexão

### Cenário 2: Rejeição de Cliente Não Autorizado

**Dado** que um processo malicioso no container tenta conectar sem certificado
**Ou** com um certificado auto-assinado inválido
**Quando** tenta abrir conexão gRPC
**Então** o Sidecar deve rejeitar o handshake TLS imediatamente
**E** logar o evento de segurança como `WARN`

### Cenário 3: Rotação de Certificados

**Dado** que o certificado SVID expira a cada 1 hora
**Quando** o agente SPIRE renova o certificado no disco/memória
**Então** o Sidecar deve recarregar o novo certificado automaticamente sem derrubar conexões ativas

### Cenário: Observabilidade

**Dado** que uma conexão mTLS é tentada
**Então** logs de auditoria devem registrar o SPIFFE ID do cliente e o resultado
**E** métricas de "mtls_handshake_errors" devem ser monitoradas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **SPIFFE Workload API:** Integrar com SPIRE Agent para obter certificados X.509.
2.  **Validação de SAN:** Verificar se o SPIFFE ID do cliente corresponde à whitelist configurada para aquele Sidecar.
3.  **Localhost Binding:** O listener gRPC deve escutar apenas em `127.0.0.1` ou Socket Unix, além de exigir mTLS.
4.  **ADR Compliance:** Seguir `ADR-YGGDRASIL-05`.

---

## Dependências

- Infraestrutura SPIRE/Svalinn operante.
- Sidecar injetado com acesso ao socket do SPIRE Agent.

## Referências

- [ADR-YGGDRASIL-05] Segurança Zero-Trust no Data Plane
- [Svalinn.md] Global PKI Authority
