---
id: ADR-BIFROST-10
title: Separação de Segurança: Svalinn (mTLS/PKI) vs Keycloak (Humanos)
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

A plataforma possui dois tipos principais de identidade:

- **Identidades de runtime** (dispositivos, serviços), que precisam continuar funcionando mesmo se o IdP estiver offline.
- **Identidades humanas** (operadores de backoffice, admins), que são interativas e toleram fluxos de login tradicionais.

Misturar esses dois mundos em um único IdP ou mecanismo de token aumenta o risco de acoplamento e de indisponibilidade na camada de pagamentos. fileciteturn3file0L209-L217

## Decisão

Separar explicitamente as responsabilidades de segurança:

- **Svalinn (PKI/mTLS):**
  - Emissão de certificados X.509 para dispositivos (SDK) e serviços (Huginn/Sidecar).
  - Zero‑Trust de runtime com autenticação matemática na camada de rede.
- **Keycloak (IDP):**
  - Autenticação de **humanos** (backoffice, portais, dashboards).
  - Fluxos OIDC/OAuth2 para consoles administrativas. fileciteturn3file0L209-L217

## Consequências

### Positivas

- Pagamentos continuam fluindo mesmo com eventuais problemas no IdP humano.
- Modelos de expiração, revogação e rotação de chaves podem ser otimizados separadamente para humanos e máquinas.
- Reduz a superfície de ataque associada a tokens Bearer em fluxos críticos de pagamento (mTLS first).

### Negativas

- Introduz mais um componente (Svalinn) na arquitetura global.
- Exige governança clara de ciclo de vida de certificados e usuários humanos.

## Alternativas Consideradas

- **Um único IdP (Keycloak) com tokens para tudo:** descartado por acoplar fluxo crítico de pagamento à disponibilidade do IdP.
- **Uso exclusivo de mTLS para humanos:** inviável em UX e adoção; métodos como OIDC são padrão de mercado para usuários humanos.

## Referências

- Zero‑Trust Networking (Google BeyondCorp).
- Boas práticas de mTLS e PKI distribuída (SPIFFE/SPIRE).
