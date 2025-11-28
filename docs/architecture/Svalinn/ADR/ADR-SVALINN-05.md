---
id: ADR-SVALINN-05
title: Onboarding de Dispositivo com Geração de Chaves em Secure Enclave e CSR Assinado pelo Svalinn
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Security Team", "Muninn Team" ]
---

## Contexto

No onboarding de dispositivos (POS, mobile, terminais), é crítico que:

- A chave privada nunca saia do dispositivo.
- Haja uma prova de autorização inicial (ex.: Activation Code) antes de emitir a identidade.
- O processo seja automatizável, repetível e auditável.

Se o servidor gerasse a chave privada e a enviasse ao dispositivo, isso criaria um ponto único de comprometimento e maior escopo de vazamento.

O fluxo descrito no Svalinn usa geração local da chave, CSR e código de ativação validado via Keycloak. fileciteturn10file0

## Decisão

Definir o fluxo de onboarding do Muninn/Svalinn com os seguintes princípios:

1. **Geração Local de Chaves:**
   - O SDK Muninn chama `GenerateKeyPair()` dentro de um **Secure Enclave / Keychain** do dispositivo.
   - A chave privada nunca deixa o hardware seguro.

2. **CSR com DeviceInfo:**
   - O SDK constrói um **Certificate Signing Request (CSR)** contendo a chave pública e metadados do dispositivo.

3. **Prova de Autorização (Activation Code):**
   - O lojista digita um código de ativação (emitido pelo backoffice).
   - O SDK envia `CSR + ActivationCode + DeviceFingerprint` para o Svalinn.

4. **Validação + Emissão:**
   - O Svalinn valida o código junto ao Keycloak (Portal/Backoffice).
   - Se válido, pede ao Vault para assinar o CSR e emite certificado e chain.

5. **Armazenamento Seguro:**
   - O SDK armazena certificado + cadeia no Keychain/Enclave junto da key privada.

## Consequências

### Positivas

- A chave privada permanece exclusivamente no dispositivo, reduzindo superfície de ataque.
- Onboarding padronizado e auditável (cada SignRequest gera log de emissão).
- O Activation Code integra de forma segura o mundo humano/portal com o mundo de identidade criptográfica. 

### Negativas

- Depende de capacidades de Secure Enclave/Keychain nos dispositivos alvo (POS mais antigos podem não ter).
- Requer UX clara para lojistas (digitar código, acompanhar status de ativação).

## Alternativas Consideradas

- **Geração de chaves no servidor**: operacionalmente simples, porém extremamente arriscado e pouco alinhado com boas práticas de PKI moderna.
- **Onboarding sem Activation Code**: reduziria fricção, mas abriria superfície para emissão indevida de identidades.

## Referências

- Padrões de onboarding de dispositivos em PKI (CSR, enrolment).
- Práticas de uso de Secure Enclaves / KeyStore em dispositivos móveis e POS.
