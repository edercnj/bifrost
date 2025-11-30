# História de Usuário: Renovação Automática de Identidade

**ID:** US-MUN-05
**TYPE:** Feature
**Epic:** Identity & Security
**Componente:** `muninn-sdk`

---

## Descrição

Como **Muninn SDK**,
Eu quero **renovar meu certificado automaticamente antes que ele expire**,
Para que **o lojista não tenha interrupção no serviço**.

---

## Critérios de Aceitação (Gherkin)

### Cenário 1: Trigger de Renovação

**Dado** que o certificado atual expira em menos de 30 dias
**Quando** o SDK inicializa
**Então** ele deve disparar o processo de rotação em background

### Cenário 2: Rotação com Sucesso

**Dado** que o processo iniciou
**Quando** o SDK obtém o novo certificado do Svalinn
**Então** ele deve substituir o antigo no Keystore de forma atômica
**E** passar a usar o novo para novas conexões

---

## Requisitos Técnicos

1.  **Autenticação:** Usar o certificado _antigo_ (ainda válido) para assinar a requisição de renovação (mTLS).
2.  **Resiliência:** Se falhar, tentar novamente no próximo boot ou agendar retry (WorkManager).
3.  **ADR Compliance:** Seguir `ADR-MUNINN-12` (Auto-Rotation).

---

## Dependências

- Certificado atual válido.
- Svalinn endpoint `RotateIdentity`.

## Referências

- [ADR-MUNINN-12] Auto-Rotation
