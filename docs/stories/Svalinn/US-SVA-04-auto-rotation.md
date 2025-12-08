# História de Usuário: Renovação Automática de Certificado (Rotate)

**ID:** US-SVA-04
**TYPE:** Feature
**Epic:** Lifecycle & Rotation
**Componente:** `svalinn-api`

---

## Descrição

Como **Dispositivo Muninn**,
Eu quero **renovar meu certificado antes que ele expire usando minha identidade atual**,
Para que **eu continue operando sem interrupção e sem precisar de intervenção humana**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Rotação Autenticada

**Dado** que tenho um certificado válido que expira em 10 dias
**E** estabeleço uma conexão mTLS com o Svalinn usando este certificado
**Quando** envio um novo CSR para o endpoint `RotateIdentity`
**Então** o Svalinn deve aceitar a requisição (pois confia no mTLS)
**E** retornar um novo certificado assinado

### Cenário 2: Certificado Expirado

**Dado** que meu certificado já expirou
**Quando** tento conectar no Svalinn para renovar
**Então** o Handshake TLS falhará
**E** eu precisarei passar pelo processo de Onboarding (US-SVA-01) novamente

### Cenário: Observabilidade

**Dado** que uma rotação ocorre
**Então** logs devem registrar a continuidade da identidade (Subject Preservation)
**E** métricas de "certificates_rotated" devem ser incrementadas

### Cenário: Validação de Deploy Local

**Dado** que o desenvolvimento da história foi concluído
**Quando** realizo o deploy no ambiente local
**Então** o deploy deve ser executado com sucesso
**E** devo testar para garantir que tudo está funcionando

---

## Requisitos Técnicos

1.  **Auth:** A autenticação é puramente mTLS. O Svalinn deve extrair a identidade do peer certificate da conexão gRPC.
2.  **Continuidade:** O novo certificado deve manter o mesmo `Subject` (MerchantID, DeviceID) do anterior.
3.  **ADR Compliance:** Seguir `ADR-SVALINN-06` (Renovação Automática).

---

## Dependências

- mTLS configurado no Ingress/Service do Svalinn.

## Referências

- [ADR-SVALINN-06] Renovação Automática
