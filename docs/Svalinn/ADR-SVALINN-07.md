---
id: ADR-SVALINN-07
title: Fluxo Transacional Zero Trust com mTLS e Assinatura de Payload pelo SDK
status: Accepted
date: 2025-11-25
deciders: [ "Bifrost Security Team", "Huginn Team", "Muninn Team" ]
---

## Contexto

A arquitetura Bifrost busca eliminar dependência de sessões e logins na jornada de pagamento, usando **identidade baseada em certificados** somada a garantias de integridade de payload.

O documento do Svalinn descreve um fluxo em que:

- O SDK assina o payload com a chave privada.
- A conexão é estabelecida via mTLS.
- O Huginn valida a assinatura usando a chave pública do certificado. fileciteturn10file0

## Decisão

Especificar o fluxo transacional seguro da seguinte forma:

1. **Assinatura de Payload:**
   - O SDK assina o corpo da requisição (ou um _canonical representation_) usando SHA-256 + chave privada local.
   - A assinatura é enviada em header/campo dedicado.

2. **Handshake mTLS:**
   - Durante a conexão, o Ingress/Sidecar exige certificado do cliente (SDK).
   - Valida a cadeia com a Root CA do Svalinn.
   - Extrai MerchantID/DeviceID de campos como SAN/SPIFFE ID.

3. **Encaminhamento ao Huginn:**
   - O Sidecar encaminha a requisição para o Huginn, anexando:
     - `X-Merchant-ID`
     - `X-Device-ID`
     - Certificado (ou fingerprint) para auditoria.

4. **Validação de Integridade no Huginn:**
   - O Huginn recalcula o hash do payload e verifica a assinatura usando a chave pública do certificado.

5. **Resposta:**
   - Huginn processa a transação e retorna resposta ao SDK.

## Consequências

### Positivas

- Propriedade Zero Trust end-to-end: identidade no certificado + integridade do payload.
- Não há necessidade de JWT/OAuth2 na linha quente da autorização.
- Torna ataques de _man-in-the-middle_ muito mais difíceis (mTLS + assinatura de payload).

### Negativas

- Complexidade maior no cliente (assinatura de payload) e no Huginn (validação de assinatura).
- Precisa de definição clara de canonicalização do payload para evitar problemas de verificação por diferenças triviais de serialização.

## Alternativas Consideradas

- **Apenas mTLS, sem assinatura de payload**: ainda robusto, mas com menor proteção contra proxies intermediários alterando conteúdo.
- **JWTs assinados no lugar de certificados**: reintroduz problemas de latência/centralização de validação de token.

## Referências

- Princípios de Zero Trust e “encrypt/authenticate everywhere”.
- Padrões de request signing (AWS Signature V4, etc.) como inspiração.
