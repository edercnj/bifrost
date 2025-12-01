---
id: ADR-BIFROST-24
title: Estratégia de Provisionamento de Identidade e Segredos (Global vs Local)
status: Accepted
date: 2025-12-01
deciders: [ "Bifrost Platform Team" ]
---

## Contexto

A arquitetura do Bifrost depende de dois componentes críticos de segurança:

1.  **Keycloak:** Identity Provider (IdP) para humanos (OIDC).
2.  **HashiCorp Vault:** Gestão de Segredos e PKI Engine (Svalinn).

Documentações anteriores (ex: `Sindri/golden-template-sindri.md`) sugeriam que o Keycloak seria uma "Base App" instalada em _cada_ Stamp. Isso cria problemas de:

- **Silos de Identidade:** Usuários teriam que ser recriados ou federados em cada região.
- **Complexidade Operacional:** Manter N clusters de Keycloak/Vault sincronizados.
- **Desperdício de Recursos:** Componentes pesados rodando em Stamps que deveriam ser efêmeros ou focados em workload.

## Decisão

1.  **Centralização no Control Plane (Genesis Stamp):**

    - **Keycloak** e **Vault** são componentes **Globais**.
    - Eles devem ser provisionados **uma única vez** pelo Sindri (ou bootstrap script) no **Genesis Stamp** (o primeiro cluster de gerenciamento).
    - Stamps de Workload (regionais) **NÃO** devem hospedar instâncias de servidor do Keycloak ou Vault.

2.  **Sindri como Provisionador:**

    - O **Sindri** é responsável por garantir que esses serviços existam no Control Plane.
    - Ao criar novos Stamps de Workload, o Sindri deve injetar apenas os **conectores**:
      - `ExternalSecrets Operator` (conectado ao Vault Global).
      - `cert-manager` (conectado ao Svalinn/Vault Global).
      - `Oauth2-Proxy` ou configurações de Ingress (conectados ao Keycloak Global).

3.  **Replicação de Performance (Opcional/Futuro):**
    - Se a latência cross-region for proibitiva para leitura de segredos, poderá ser utilizado **Vault Performance Standby** ou **Keycloak Cross-DC Replication** nos Stamps Regionais, mas sempre como _réplicas_ gerenciadas, nunca como autoridades independentes.

## Consequências

### Positivas

- **Fonte Única da Verdade:** Um único diretório de usuários e uma única raiz de confiança PKI.
- **Stamps Mais Leves:** Workload Stamps focam apenas em processar transações (Huginn/Yggdrasil).
- **Operação Simplificada:** Menos clusters de estado crítico para gerenciar e fazer backup.

### Negativas

- **Dependência do Control Plane:** Se o Genesis Stamp cair, a criação de novos recursos e logins humanos param (runtime de pagamentos continua via mTLS/Svalinn, que tem cache local).
- **Latência de Boot:** Pods em regiões distantes podem demorar ms a mais para buscar segredos no boot (mitigado por cache local do ExternalSecrets).

## Referências

- [ADR-BIFROST-10](./ADR-BIFROST-10.md): Separação de Segurança (Svalinn vs Keycloak).
- [ADR-SINDRI-01](../../Sindri/ADR/ADR-SINDRI-01.md): Global Orchestrator.
