---
id: ADR-SVALINN-03
title: Hierarquia de Confiança com Root CA Offline e Intermediate CA no Vault
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Security Team" ]
---

## Contexto

Manter a chave privada da Root CA online é extremamente arriscado:

- Se comprometida, toda a cadeia de certificados emitidos perde a confiabilidade.
- Revogar a Root CA é um evento catastrófico e difícil de recuperar (exige reinstalar toda confiança em todos os dispositivos/serviços).

Por outro lado, o sistema precisa emitir certificados com frequência (onboarding, rotação), o que exige uma autoridade emissora disponível.

O Svalinn especifica o uso de uma **Bifrost Root CA offline** e uma **Intermediate CA** operacional no Vault. fileciteturn10file0

## Decisão

Adotar uma **hierarquia híbrida de CA**, com:

1. **Bifrost Root CA (Offline):**
   - Gerada em ambiente air-gapped, sem conexão à internet.
   - Chave privada armazenada em mídia física segura (ex.: USB criptografado em cofre físico).
   - Usada apenas para assinar certificados de intermediárias, em janelas controladas.

2. **Svalinn Intermediate CA (Online via Vault):**
   - O Vault gera um CSR para a Intermediate CA.
   - O CSR é assinado pela Root offline, e o certificado resultante é carregado de volta no Vault.
   - O Vault, rodando em ambiente controlado, emite certificados leaf (dispositivos/serviços).

3. **Leaf Certificates (Dispositivos/Serviços):**
   - Emitidos pela Intermediate CA (Vault).
   - Cadeia: Leaf → Intermediate → Root.

## Consequências

### Positivas

- A chave mais sensível (Root) nunca fica online, reduzindo dramaticamente a superfície de ataque.
- Em caso de comprometimento do Vault ou Intermediate CA, é possível **revogar a intermediária**, preservar a Root e reconstruir confiança por meio de nova intermediária.
- Cadeia de confiança padrão e compatível com validação em qualquer Célula ou Stamp.

### Negativas

- Operação da Root offline exige processos manuais bem definidos (cerimônias de assinatura, transporte físico de arquivos).
- Requer atenção a prazos de validade das intermediárias para evitar expiração não planejada.

## Alternativas Consideradas

- **Root CA online única**: operacionalmente mais simples, porém inaceitável do ponto de vista de segurança.
- **Várias Roots independentes por região**: dificultaria a validação global e geraria fragmentação na cadeia de confiança.

## Referências

- Boas práticas de PKI corporativa (modelo Root offline + Intermediárias online).
- RFC 5280 – Internet X.509 Public Key Infrastructure Certificate and CRL Profile.
