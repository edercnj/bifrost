---
id: ADR-SVALINN-01
title: Svalinn como Autoridade Global de PKI e Base de Zero Trust no Bifrost
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Security Team", "Bifrost Platform Team" ]
---

## Contexto

A plataforma Bifrost precisa de um modelo de autenticação e identidade que:

- Não dependa de logins frequentes ou tokens de sessão em pleno fluxo transacional.
- Continue operando mesmo que serviços de identidade (ex.: Keycloak) estejam degradados.
- Seja uniforme para **dispositivos (Muninn)** e **serviços (Huginn/Sidecars)**.

Modelos tradicionais baseados apenas em JWT/OAuth2 trazem:

- Latência adicional a cada chamada (validação de token, introspecção, cache de chave pública).
- Forte dependência de serviços centrais de identidade no caminho quente da transação.

O documento do Svalinn define o mesmo como **Global PKI Authority / Certificate Manager**, cujo objetivo é dar identidade criptográfica forte (certificados X.509) a dispositivos e serviços, permitindo autenticação por mTLS diretamente na camada de transporte TLS. fileciteturn10file0

## Decisão

Definir o **Svalinn** como o componente de **PKI global** da plataforma, responsável por:

- Emitir e gerenciar certificados X.509 para:
  - Dispositivos Muninn (SDKs).
  - Serviços internos (Huginn, Sidecars, Ingress, etc.).
- Estabelecer o modelo **Zero Trust** baseado em:
  - Autenticação mútua TLS (**mTLS**) como requisito para qualquer comunicação relevante.
  - Identidade derivada de certificados, não de sessões.

No caminho crítico de pagamentos:

- Não haverá dependência em JWT/OAuth2 para autenticar o chamador.
- A identidade será verificada matematicamente durante o handshake TLS, com base na cadeia de certificados emitidos pelo Svalinn.

## Consequências

### Positivas

- **Resiliência**: transações continuam fluindo mesmo se Keycloak ou outros serviços de identidade estiverem indisponíveis.
- **Baixa latência**: autenticação acontece no handshake TLS, sem chamadas extras de validação de token.
- **Modelo unificado** de identidade para pessoas (via dispositivos Muninn) e workloads (serviços, sidecars).

### Negativas

- Aumenta a complexidade operacional de PKI (emissão, rotação, revogação, cadeia de confiança).
- Exige que toda a malha de serviços esteja preparada para operar com mTLS (cert-manager, sidecars, rota de certificados etc.).

## Alternativas Consideradas

- **JWT/OAuth2 em todas as chamadas**: mais simples do ponto de vista conceitual, mas com maior latência e dependência forte de serviços centrais.
- **API Keys ou HMACs por cliente**: não escala bem, difícil de revogar com granularidade, e não oferece o mesmo modelo de identidade forte por dispositivo.

## Referências

- Conceito de Zero Trust Networking (Google BeyondCorp, NIST Zero Trust Architecture).
- Práticas de mTLS em malhas de serviço (SPIFFE/SPIRE, service meshes).
